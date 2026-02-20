import { ethers, network } from "hardhat";

async function moveBlocks(blocks: number) {
  for (let index = 0; index < blocks; index += 1) {
    await network.provider.send("evm_mine");
  }
}

async function moveTime(seconds: number) {
  await network.provider.send("evm_increaseTime", [seconds]);
  await network.provider.send("evm_mine");
}

async function main() {
  const governanceAddressRaw = process.env.GOVERNANCE_ADDRESS;
  const treasuryAddressRaw = process.env.TREASURY_ADDRESS;

  const governanceAddress = governanceAddressRaw?.trim();
  const treasuryAddress = treasuryAddressRaw?.trim();

  if (!governanceAddress || !treasuryAddress) {
    throw new Error("Set GOVERNANCE_ADDRESS and TREASURY_ADDRESS in environment");
  }

  if (!ethers.isAddress(governanceAddress)) {
    throw new Error(`Invalid GOVERNANCE_ADDRESS: ${governanceAddress}`);
  }
  if (!ethers.isAddress(treasuryAddress)) {
    throw new Error(`Invalid TREASURY_ADDRESS: ${treasuryAddress}`);
  }

  const governance = await ethers.getContractAt("DAOGovernance", ethers.getAddress(governanceAddress));
  const treasury = await ethers.getContractAt("Treasury", ethers.getAddress(treasuryAddress));

  const signers = await ethers.getSigners();
  const members = signers.slice(1, 9);

  const stakes = ["20", "15", "10", "8", "7", "5", "3", "2"];
  for (let index = 0; index < members.length; index += 1) {
    const depositTx = await governance.connect(members[index]).deposit({ value: ethers.parseEther(stakes[index]) });
    await depositTx.wait();
  }

  const proposer = members[0];
  const recipient = members[7];

  const createOperational = await governance
    .connect(proposer)
    .propose(2, recipient.address, ethers.parseEther("1"), "Operational tooling payment");
  await createOperational.wait();
  await moveBlocks(2);

  await (await governance.connect(members[1]).castVote(1, 1)).wait();
  await (await governance.connect(members[2]).castVote(1, 1)).wait();
  await moveBlocks(10);
  await (await governance.queue(1)).wait();

  const createExperimental = await governance
    .connect(proposer)
    .propose(1, recipient.address, ethers.parseEther("3"), "Experimental seed allocation");
  await createExperimental.wait();
  await moveBlocks(2);
  await (await governance.connect(members[3]).castVote(2, 1)).wait();
  await (await governance.connect(members[4]).castVote(2, 0)).wait();

  const createHighConviction = await governance
    .connect(proposer)
    .propose(0, recipient.address, ethers.parseEther("5"), "High conviction investment");
  await createHighConviction.wait();
  await moveBlocks(2);
  await (await governance.connect(members[0]).castVote(3, 1)).wait();
  await (await governance.connect(members[1]).castVote(3, 1)).wait();
  await (await governance.connect(members[2]).castVote(3, 1)).wait();
  await (await governance.connect(members[3]).castVote(3, 1)).wait();
  await moveBlocks(25);
  await (await governance.queue(3)).wait();
  await moveTime(7 * 24 * 60 * 60 + 5);
  await (await governance.execute(3)).wait();

  const treasuryBalance = await treasury.totalBalance();
  console.log("Seed complete.");
  console.log("Treasury Balance:", treasuryBalance.toString());
}

main().catch((error) => {
  console.error(error);
  process.exitCode = 1;
});