import { expect } from "chai";
import { ethers } from "hardhat";
import { loadFixture } from "@nomicfoundation/hardhat-network-helpers";
import { deployFixture, increaseTime, mineBlocks } from "./helpers";

describe("DAOGovernance - timelock", function () {
  it("queues succeeded proposals and blocks execution before eta", async function () {
    const { governance, alice, bob, carol } = await loadFixture(deployFixture);

    await governance.connect(alice).propose(2, bob.address, ethers.parseEther("0.5"), "Operational expense");
    await mineBlocks(2);
    await governance.connect(bob).castVote(1, 1);
    await governance.connect(carol).castVote(1, 1);
    await mineBlocks(10);

    await governance.queue(1);
    expect(await governance.getProposalState(1)).to.equal(4);
    await expect(governance.execute(1)).to.be.reverted;
  });

  it("executes after timelock and prevents double execution", async function () {
    const { governance, treasury, alice, bob, carol } = await loadFixture(deployFixture);

    await governance.connect(alice).propose(2, bob.address, ethers.parseEther("0.6"), "Ops spend");
    await mineBlocks(2);
    await governance.connect(bob).castVote(1, 1);
    await governance.connect(carol).castVote(1, 1);
    await mineBlocks(10);
    await governance.queue(1);

    const beforeBalance = await ethers.provider.getBalance(bob.address);
    await increaseTime(24 * 60 * 60 + 5);
    await governance.execute(1);
    const afterBalance = await ethers.provider.getBalance(bob.address);
    expect(afterBalance).to.be.greaterThan(beforeBalance);
    await expect(governance.execute(1)).to.be.reverted;

    const treasuryBalance = await treasury.totalBalance();
    expect(treasuryBalance).to.be.greaterThan(0);
  });

  it("allows guardian cancellation and marks queued proposals expired past grace", async function () {
    const { governance, alice, bob, carol } = await loadFixture(deployFixture);

    await governance.connect(alice).propose(1, bob.address, ethers.parseEther("1"), "Cancelable proposal");
    await mineBlocks(2);
    await governance.connect(bob).castVote(1, 1);
    await governance.connect(carol).castVote(1, 1);
    await mineBlocks(20);
    await governance.queue(1);
    await governance.cancel(1);
    expect(await governance.getProposalState(1)).to.equal(6);

    await governance.connect(alice).propose(2, bob.address, ethers.parseEther("0.5"), "Expiry proposal");
    await mineBlocks(2);
    await governance.connect(bob).castVote(2, 1);
    await governance.connect(carol).castVote(2, 1);
    await mineBlocks(20);
    await governance.queue(2);
    await increaseTime(8 * 24 * 60 * 60 + 5);
    expect(await governance.getProposalState(2)).to.equal(7);
  });
});