import { expect } from "chai";
import { network } from "hardhat";

describe("SimpleDAO System", function () {
  let token: any, dao: any;
  let owner: any, member1: any, member2: any, outsider: any;
  let ethers: any, networkHelpers: any;

  beforeEach(async function () {
    const connection = await network.connect();
    ethers = connection.ethers;
    networkHelpers = connection.networkHelpers;

    [owner, member1, member2, outsider] = await ethers.getSigners();

    const GovToken = await ethers.getContractFactory("GovToken");
    token = await GovToken.deploy();

    const SimpleDAO = await ethers.getContractFactory("SimpleDAO");
    dao = await SimpleDAO.deploy(await token.getAddress());

    // Phân bổ token: owner 60%, member1 25%, member2 15%
    await token.transfer(member1.address, ethers.parseEther("250000"));
    await token.transfer(member2.address, ethers.parseEther("150000"));

    // Nạp 10 ETH vào ngân quỹ DAO
    await owner.sendTransaction({
      to: await dao.getAddress(),
      value: ethers.parseEther("10"),
    });
  });

  it("Full Lifecycle: Create proposal, vote, and execute transfer", async function () {
    const amount = ethers.parseEther("2");
    await expect(
      dao.connect(member1).createProposal(member2.address, amount, "Buy servers")
    ).to.emit(dao, "ProposalCreated");

    // Member 1 (25%) vote Yes -> Đạt Quorum (20%) và Majority
    await expect(dao.connect(member1).vote(1, true)).to.emit(dao, "Voted");

    // Tua nhanh thời gian qua 3 phút (185 giây)
    await networkHelpers.time.increase(185);

    const balanceBefore = await ethers.provider.getBalance(member2.address);
    await expect(dao.executeProposal(1)).to.emit(dao, "ProposalExecuted");
    const balanceAfter = await ethers.provider.getBalance(member2.address);

    expect(balanceAfter - balanceBefore).to.equal(amount);
  });

  it("Failure 1: Revert when non-token holder creates proposal", async function () {
    await expect(
      dao.connect(outsider).createProposal(outsider.address, ethers.parseEther("1"), "Hack")
    ).to.be.revertedWith("Must hold governance tokens");
  });

  it("Failure 2: Revert when user votes twice on the same proposal", async function () {
    await dao.connect(member1).createProposal(member2.address, ethers.parseEther("1"), "Marketing");
    await dao.connect(member1).vote(1, true);
    await expect(dao.connect(member1).vote(1, true)).to.be.revertedWith("Already voted");
  });

  it("Failure 3: Revert when executing before voting deadline", async function () {
    await dao.connect(member1).createProposal(member2.address, ethers.parseEther("1"), "Early exec");
    await dao.connect(member1).vote(1, true);
    await expect(dao.executeProposal(1)).to.be.revertedWith("Voting still active");
  });

  it("Failure 4: Revert when quorum is not reached", async function () {
    await dao.connect(member2).createProposal(member2.address, ethers.parseEther("1"), "Low votes");
    // Member 2 chỉ có 15% (< 20% Quorum)
    await dao.connect(member2).vote(1, true);
    await networkHelpers.time.increase(185);
    await expect(dao.executeProposal(1)).to.be.revertedWith("Quorum not reached");
  });

  it("Failure 5: Revert when majority is not reached", async function () {
    await dao.connect(member1).createProposal(member2.address, ethers.parseEther("1"), "Rejected prop");
    await dao.connect(member1).vote(1, false); // 25% Vote NO
    await networkHelpers.time.increase(185);
    await expect(dao.executeProposal(1)).to.be.revertedWith("Majority not reached");
  });
});