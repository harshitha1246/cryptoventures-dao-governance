import { expect } from "chai";
import { ethers } from "hardhat";
import { loadFixture } from "@nomicfoundation/hardhat-network-helpers";
import { anyValue } from "@nomicfoundation/hardhat-chai-matchers/withArgs";
import { deployFixture, mineBlocks } from "./helpers";

describe("DAOGovernance - lifecycle", function () {
  it("creates proposals with unique IDs and proper pending->active transition", async function () {
    const { governance, alice, bob } = await loadFixture(deployFixture);

    await expect(governance.connect(alice).propose(0, bob.address, ethers.parseEther("1"), "Seed allocation"))
      .to.emit(governance, "ProposalCreated")
      .withArgs(1, alice.address, 0, ethers.parseEther("1"), bob.address, "Seed allocation", anyValue, anyValue);

    await governance.connect(alice).propose(1, bob.address, ethers.parseEther("1"), "Experiment");
    const proposalOne = await governance.getProposal(1);
    const proposalTwo = await governance.getProposal(2);
    expect(proposalOne.id).to.equal(1);
    expect(proposalTwo.id).to.equal(2);
    expect(await governance.getProposalState(1)).to.equal(1);

    await mineBlocks(2);
    expect(await governance.getProposalState(1)).to.equal(1);
  });

  it("marks proposals defeated when zero votes or approval threshold is not met", async function () {
    const { governance, alice, bob, carol, dave } = await loadFixture(deployFixture);

    await governance.connect(alice).propose(1, bob.address, ethers.parseEther("1"), "No quorum path");
    await mineBlocks(20);
    expect(await governance.getProposalState(1)).to.equal(2);

    await governance.connect(alice).propose(2, bob.address, ethers.parseEther("0.5"), "Failed approval path");
    await mineBlocks(2);
    await governance.connect(bob).castVote(2, 1);
    await governance.connect(carol).castVote(2, 0);
    await governance.connect(dave).castVote(2, 0);
    await mineBlocks(20);
    expect(await governance.getProposalState(2)).to.equal(2);
  });

  it("prevents queue when threshold/quorum are not met", async function () {
    const { governance, alice, bob } = await loadFixture(deployFixture);

    await governance.connect(alice).propose(0, bob.address, ethers.parseEther("1"), "High conviction");
    await mineBlocks(2);
    await governance.connect(bob).castVote(1, 0);
    await mineBlocks(20);
    await expect(governance.queue(1)).to.be.reverted;
  });
});
