import { expect } from "chai";
import { ethers } from "hardhat";
import { AdvancedPiggyBank, AdvancedPiggyBankFactory } from "../typechain-types";
import { SignerWithAddress } from "@nomicfoundation/hardhat-ethers/signers";

describe("AdvancedPiggyBank", function () {
  let piggyBank: AdvancedPiggyBank;
