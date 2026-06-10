const { expect } = require("chai");
const { ethers } = require("hardhat");
const { time } = require("@nomicfoundation/hardhat-network-helpers");

describe("StakingRewards", function () {
  let staking, stakeToken, rewardToken, owner, alice;
  const STAKE = ethers.parseEther("100");
  const RATE = ethers.parseEther("1"); // 1 reward token / second

  beforeEach(async function () {
    [owner, alice] = await ethers.getSigners();

    const Mock = await ethers.getContractFactory("MockERC20");
    stakeToken = await Mock.deploy("Stake", "STK");
    rewardToken = await Mock.deploy("Reward", "RWD");

    const Staking = await ethers.getContractFactory("StakingRewards");
    staking = await Staking.deploy(
      await stakeToken.getAddress(),
      await rewardToken.getAddress(),
      owner.address
    );

    // Fund the staking contract with rewards, set the rate
    await rewardToken.mint(await staking.getAddress(), ethers.parseEther("1000000"));
    await staking.setRewardRate(RATE);

    // Give Alice stake tokens + approve
    await stakeToken.mint(alice.address, STAKE);
    await stakeToken.connect(alice).approve(await staking.getAddress(), STAKE);
  });

  it("accrues rewards over time for the sole staker", async function () {
    await staking.connect(alice).stake(STAKE);
    await time.increase(100); // ~100 seconds

    // Sole staker earns ~ rate * elapsed (allowing 1s of block drift)
    const earned = await staking.earned(alice.address);
    expect(earned).to.be.closeTo(RATE * 100n, RATE * 2n);
  });

  it("pays out claimed rewards to the user", async function () {
    await staking.connect(alice).stake(STAKE);
    await time.increase(50);

    const before = await rewardToken.balanceOf(alice.address);
    await staking.connect(alice).getReward();
    const after = await rewardToken.balanceOf(alice.address);

    expect(after - before).to.be.gt(0);
  });

  it("lets the user withdraw their full stake", async function () {
    await staking.connect(alice).stake(STAKE);
    await staking.connect(alice).withdraw(STAKE);
    expect(await stakeToken.balanceOf(alice.address)).to.equal(STAKE);
    expect(await staking.totalStaked()).to.equal(0n);
  });

  it("reverts on zero-amount stake", async function () {
    await expect(staking.connect(alice).stake(0))
      .to.be.revertedWithCustomError(staking, "ZeroAmount");
  });
});
