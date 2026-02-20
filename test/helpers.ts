import { ethers, network } from "hardhat";

export async function mineBlocks(blocks: number) {
  for (let index = 0; index < blocks; index += 1) {
    await network.provider.send("evm_mine");
  }
}

export async function increaseTime(seconds: number) {
  await network.provider.send("evm_increaseTime", [seconds]);
  await network.provider.send("evm_mine");
}

export async function deployFixture() {
  const [admin, alice, bob, carol, dave, eve, frank] = await ethers.getSigners();

  const Treasury = await ethers.getContractFactory("Treasury");
  const treasury = await Treasury.deploy(admin.address);
  await treasury.waitForDeployment();

  const Governance = await ethers.getContractFactory("DAOGovernance");
  const governance = await Governance.deploy(
    admin.address,
    await treasury.getAddress(),
    1,
    12,
    4,
    ethers.parseUnits("1", 9),
    ethers.parseEther("1")
  );
  await governance.waitForDeployment();

  const governanceRole = ethers.keccak256(ethers.toUtf8Bytes("GOVERNANCE_ROLE"));
  await (await treasury.grantRole(governanceRole, await governance.getAddress())).wait();

  await (await governance.connect(alice).deposit({ value: ethers.parseEther("10") })).wait();
  await (await governance.connect(bob).deposit({ value: ethers.parseEther("8") })).wait();
  await (await governance.connect(carol).deposit({ value: ethers.parseEther("6") })).wait();
  await (await governance.connect(dave).deposit({ value: ethers.parseEther("4") })).wait();
  await (await governance.connect(eve).deposit({ value: ethers.parseEther("2") })).wait();

  return {
    admin,
    alice,
    bob,
    carol,
    dave,
    eve,
    frank,
    treasury,
    governance
  };
}