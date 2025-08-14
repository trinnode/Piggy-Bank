// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

/**
 * @title IAdvancedPiggyBankFactory
 * @dev Interface for the AdvancedPiggyBankFactory contract
 */
interface IAdvancedPiggyBankFactory {
    struct FactoryStats {
        uint256 totalPiggyBanks;
        uint256 totalValueLocked;
        uint256 totalPenalties;
        uint256 activeUsers;
    }

    // Events
    event PiggyBankCreated(
        address indexed user,
        address indexed piggyBank,
        address indexed referrer,
        uint256 creationFee
    );
    
    event FeeRateUpdated(uint256 newFeeRate);
    event ReferralRewardPaid(address indexed referrer, uint256 reward);
    event TreasuryUpdated(address indexed newTreasury);

    // Functions
    function createPiggyBank(address _referrer) external payable;
    function claimReferralRewards() external;
    
    // View functions
    function getUserPiggyBank(address _user) external view returns (address);
    function getAllPiggyBanks() external view returns (address[] memory);
    function getFactoryStats() external view returns (FactoryStats memory);
    function getReferralRewards(address _user) external view returns (uint256);
}
