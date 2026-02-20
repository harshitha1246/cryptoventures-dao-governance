import { ethers } from "hardhat";

async function main() {
  const [deployer] = await ethers.getSigners();

  console.log(`Deploying with: ${deployer.address}`);

  const Treasury = await ethers.getContractFactory("Treasury");
  const treasury = await Treasury.deploy(deployer.address);
  await treasury.waitForDeployment();

  const Governance = await ethers.getContractFactory("DAOGovernance");
  const governance = await Governance.deploy(
    deployer.address,
    await treasury.getAddress(),
    1,
    20,
    8,
    ethers.parseUnits("2", 9),
    ethers.parseEther("2")
  );
  await governance.waitForDeployment();

  const governanceRole = ethers.keccak256(ethers.toUtf8Bytes("GOVERNANCE_ROLE"));
  const grantTx = await treasury.grantRole(governanceRole, await governance.getAddress());
  await grantTx.wait();

  console.log("Treasury:", await treasury.getAddress());
  console.log("Governance:", await governance.getAddress());
  console.log("Deployment complete.");
}

main().catch((error) => {
  console.error(error);
  process.exitCode = 1;
});