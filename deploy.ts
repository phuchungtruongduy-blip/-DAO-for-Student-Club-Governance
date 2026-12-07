import { network } from "hardhat";

async function main() {
  const { ethers } = await network.connect();
  const [deployer, member1, member2] = await ethers.getSigners();

  const GovToken = await ethers.getContractFactory("GovToken");
  const token = await GovToken.deploy();
  await token.waitForDeployment();
  const tokenAddr = await token.getAddress();

  const SimpleDAO = await ethers.getContractFactory("SimpleDAO");
  const dao = await SimpleDAO.deploy(tokenAddr);
  await dao.waitForDeployment();
  const daoAddr = await dao.getAddress();

  await token.transfer(member1.address, ethers.parseEther("300000"));
  await token.transfer(member2.address, ethers.parseEther("200000"));

  await deployer.sendTransaction({
    to: daoAddr,
    value: ethers.parseEther("10"),
  });

  console.log("GovToken deployed to:", tokenAddr);
  console.log("SimpleDAO deployed to:", daoAddr);
}

main().catch((error) => {
  console.error(error);
  process.exitCode = 1;
});