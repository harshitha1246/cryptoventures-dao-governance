import { expect } from "chai";
import { ethers } from "hardhat";
import { loadFixture } from "@nomicfoundation/hardhat-network-helpers";
import { deployFixture, increaseTime, mineBlocks } from "./helpers";

describe("Treasury - allocation and transfer safety", function () {
  it("tracks category-specific available balances", async function () {
    const { treasury } = await loadFixture(deployFixture);
    const totalDeposited = ethers.parseEther("30");

    const highConviction = await treasury.availableForType(0);
    const experimental = await treasury.availableForType(1);
    const operational = await treasury.availableForType(2);

    expect(highConviction).to.equal((totalDeposited * 6000n) / 10000n);
    expect(experimental).to.equal((totalDeposited * 3000n) / 10000n);
    expect(operational).to.equal((totalDeposited * 1000n) / 10000n);
  });

  it("rejects proposal creation that exceeds available category funds", async function () {
    const { governance, alice, bob } = await loadFixture(deployFixture);

    await expect(governance.connect(alice).propose(2, bob.address, ethers.parseEther("4"), "Too large ops"))
      .to.be.reverted;
  });

  it("fails execution gracefully if category funds become insufficient before execute", async function () {
    const { governance, alice, bob, carol, dave } = await loadFixture(deployFixture);

    await governance.connect(alice).propose(2, bob.address, ethers.parseEther("2"), "Ops spend one");
    await mineBlocks(2);
    await governance.connect(bob).castVote(1, 1);
    await governance.connect(carol).castVote(1, 1);
    await mineBlocks(10);
    await governance.queue(1);

    await governance.connect(alice).propose(2, bob.address, ethers.parseEther("2"), "Ops spend two");
    await mineBlocks(2);
    await governance.connect(bob).castVote(2, 1);
    await governance.connect(dave).castVote(2, 1);
    await mineBlocks(10);
    await governance.queue(2);

    await increaseTime(24 * 60 * 60 + 2);
    await governance.execute(1);
    await expect(governance.execute(2)).to.be.reverted;
  });
});