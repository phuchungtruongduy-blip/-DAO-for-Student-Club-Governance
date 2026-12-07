// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import "@openzeppelin/contracts/access/Ownable.sol";

contract SimpleDAO is Ownable {
    IERC20 public immutable govToken;
    uint256 public quorumPercentage = 20; // Tối thiểu 20% tổng cung tham gia bầu
    uint256 public votingDuration = 3 minutes; // Khung thời gian bỏ phiếu (3 phút để dễ demo)
    uint256 public proposalCount;

    // TỐI ƯU GAS (Struct Packing):
    // Gom address (20B) + uint48 (6B) + bool (1B) = 27 bytes <= 32 bytes vào chung 1 Storage Slot
    struct Proposal {
        address payable recipient;
        uint48 deadline;
        bool executed;
        uint256 amount;
        uint256 yesVotes;
        uint256 noVotes;
        string description;
    }

    mapping(uint256 => Proposal) public proposals;
    mapping(uint256 => mapping(address => bool)) public hasVoted;

    // Events cho mọi thay đổi trạng thái quan trọng
    event ProposalCreated(
        uint256 indexed id,
        address indexed proposer,
        address recipient,
        uint256 amount,
        string description,
        uint256 deadline
    );
    event Voted(uint256 indexed proposalId, address indexed voter, bool support, uint256 weight);
    event ProposalExecuted(uint256 indexed id, address indexed recipient, uint256 amount);
    event FundsDeposited(address indexed sender, uint256 amount);
    event QuorumUpdated(uint256 newQuorum);

    constructor(address _govToken) Ownable(msg.sender) {
        govToken = IERC20(_govToken);
    }

    // Nhận ETH nạp vào ngân quỹ (Treasury)
    receive() external payable {
        emit FundsDeposited(msg.sender, msg.value);
    }

    // Access Control: Chỉ Owner được chỉnh tỷ lệ Quorum
    function setQuorum(uint256 _newQuorum) external onlyOwner {
        require(_newQuorum > 0 && _newQuorum <= 100, "Invalid quorum");
        quorumPercentage = _newQuorum;
        emit QuorumUpdated(_newQuorum);
    }

    // 1. Tạo đề xuất chi tiêu quỹ
    function createProposal(
        address payable _recipient,
        uint256 _amount,
        string calldata _description
    ) external returns (uint256) {
        require(govToken.balanceOf(msg.sender) > 0, "Must hold governance tokens");
        require(_recipient != address(0), "Invalid recipient");
        require(_amount <= address(this).balance, "Insufficient treasury funds");

        proposalCount++;
        uint48 deadline = uint48(block.timestamp + votingDuration);

        proposals[proposalCount] = Proposal({
            recipient: _recipient,
            deadline: deadline,
            executed: false,
            amount: _amount,
            yesVotes: 0,
            noVotes: 0,
            description: _description
        });

        emit ProposalCreated(proposalCount, msg.sender, _recipient, _amount, _description, deadline);
        return proposalCount;
    }

    // 2. Bỏ phiếu trong khung thời gian quy định
    function vote(uint256 _proposalId, bool _support) external {
        Proposal storage p = proposals[_proposalId];
        require(_proposalId > 0 && _proposalId <= proposalCount, "Proposal does not exist");
        require(block.timestamp <= p.deadline, "Voting window closed");
        require(!hasVoted[_proposalId][msg.sender], "Already voted");

        uint256 voterWeight = govToken.balanceOf(msg.sender);
        require(voterWeight > 0, "No voting power");

        hasVoted[_proposalId][msg.sender] = true;

        if (_support) {
            p.yesVotes += voterWeight;
        } else {
            p.noVotes += voterWeight;
        }

        emit Voted(_proposalId, msg.sender, _support, voterWeight);
    }

    // 3. Thực thi đề xuất & tự động chuyển tiền khi đạt Quorum và Majority
    function executeProposal(uint256 _proposalId) external {
        Proposal storage p = proposals[_proposalId];
        require(_proposalId > 0 && _proposalId <= proposalCount, "Proposal does not exist");
        require(block.timestamp > p.deadline, "Voting still active");
        require(!p.executed, "Already executed");

        uint256 totalVotes = p.yesVotes + p.noVotes;
        uint256 requiredQuorum = (govToken.totalSupply() * quorumPercentage) / 100;

        require(totalVotes >= requiredQuorum, "Quorum not reached");
        require(p.yesVotes > p.noVotes, "Majority not reached");
        require(address(this).balance >= p.amount, "Insufficient treasury balance");

        // Checks-Effects-Interactions: Đổi trạng thái trước khi chuyển tiền
        p.executed = true;

        (bool success, ) = p.recipient.call{value: p.amount}("");
        require(success, "ETH transfer failed");

        emit ProposalExecuted(_proposalId, p.recipient, p.amount);
    }
}