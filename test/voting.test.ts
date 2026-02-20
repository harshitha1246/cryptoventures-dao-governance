import { expect } from "chai";
import { ethers } from "hardhat";
import { loadFixture } from "@nomicfoundation/hardhat-network-helpers";
import { deployFixture, mineBlocks } from "./helpers";

describe("DAOGovernance - voting and delegation", function () {
  it("uses square-root weighted voting power", async function () {
    const { governance, alice } = await loadFixture(deployFixture);
    const power = await governance.getVotingPower(alice.address);
    expect(power).to.equal(ethers.parseUnits("3162277660", 0));
  });

  it("allows one vote per member only during active window", async function () {
    const { governance, alice, bob } = await loadFixture(deployFixture);
    await governance.connect(alice).propose(1, bob.address, ethers.parseEther("1"), "Vote timing");
    await governance.connect(bob).castVote(1, 1);
    await expect(governance.connect(bob).castVote(1, 1)).to.be.reverted;

    await mineBlocks(20);
    await expect(governance.connect(alice).castVote(1, 1)).to.be.reverted;
  });

  it("includes delegated power automatically when delegate votes", async function () {
    const { governance, alice, bob, carol } = await loadFixture(deployFixture);
    await governance.connect(alice).propose(2, bob.address, ethers.parseEther("0.8"), "Delegation path");
    await mineBlocks(2);

    const bobPower = await governance.getVotingPower(bob.address);
    const carolPower = await governance.getVotingPower(carol.address);

    await governance.connect(carol).delegate(1, bob.address);
    await governance.connect(bob).castVote(1, 1);

    const receipt = await governance.receipts(1, bob.address);
    expect(receipt.votes).to.equal(bobPower + carolPower);
    await expect(governance.connect(carol).castVote(1, 1)).to.be.reverted;
  });

  it("supports revocation and prevents delegation loops", async function () {
    const { governance, alice, bob, carol } = await loadFixture(deployFixture);
    await governance.connect(alice).propose(1, bob.address, ethers.parseEther("0.5"), "Loop checks");
    await mineBlocks(2);

    await governance.connect(bob).delegate(1, carol.address);
    await expect(governance.connect(carol).delegate(1, bob.address)).to.be.reverted;

    await governance.connect(bob).delegate(1, ethers.ZeroAddress);
    await governance.connect(bob).castVote(1, 1);
    const receipt = await governance.receipts(1, bob.address);
    expect(receipt.hasVoted).to.equal(true);
  });
});