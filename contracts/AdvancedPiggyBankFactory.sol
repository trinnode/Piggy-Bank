// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

import "./AdvancedPiggyBank.sol";
import "@openzeppelin/contracts/access/Ownable.sol";
import "@openzeppelin/contracts/security/ReentrancyGuard.sol";
import "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";

/**
 * @title AdvancedPiggyBankFactory
 * @dev Factory contract for creating and managing AdvancedPiggyBank instances
 * @notice Features referral system, fee management, and batch operations
 */
contract AdvancedPiggyBankFactory is Ownable, ReentrancyGuard {
    using SafeERC20 for IERC20;

    // Custom errors
    error UserAlreadyHasPiggyBank();
    error InvalidPiggyBank();
    error InvalidFeeRate();
    error InvalidReferrer();
    error Unauthorized();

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
    event BatchOperationCompleted(uint256 count);

    // State variables
    mapping(address => address) public userToPiggyBank;
    mapping(address => bool) public isValidPiggyBank;
    mapping(address => uint256) public referralRewards;
    mapping(address => uint256) public userStats;
    
    address[] public allPiggyBanks;
    address public treasury;
    uint256 public creationFeeRate; // Basis points (100 = 1%)
    uint256 public referralRewardRate; // Basis points
    uint256 public totalFeesCollected;
    
    // Constants
    uint256 public constant MAX_FEE_RATE = 1000; // 10%
    uint256 public constant MAX_REFERRAL_RATE = 500; // 5%

    // Statistics
    struct FactoryStats {
        uint256 totalPiggyBanks;
        uint256 totalValueLocked;
        uint256 totalPenalties;
        uint256 activeUsers;
    }

    FactoryStats public factoryStats;

    // Constructor
    constructor(
        address _treasury,
        uint256 _creationFeeRate,
        uint256 _referralRewardRate
    ) {
        treasury = _treasury;
        creationFeeRate = _creationFeeRate;
        referralRewardRate = _referralRewardRate;
    }

    /**
     * @dev Create a new piggy bank with optional referrer
     * @param _referrer Address of referrer (can be zero)
     */
    function createPiggyBank(address _referrer) external payable nonReentrant {
        if (userToPiggyBank[msg.sender] != address(0)) revert UserAlreadyHasPiggyBank();
        if (_referrer == msg.sender) revert InvalidReferrer();

        uint256 creationFee = 0;
        if (creationFeeRate > 0) {
            creationFee = (msg.value * creationFeeRate) / 10000;
            if (msg.value < creationFee) revert InvalidAmount();
        }

        // Deploy new piggy bank
        AdvancedPiggyBank piggyBank = new AdvancedPiggyBank();
        
        // Initialize piggy bank
        piggyBank.transferOwnership(msg.sender);

        userToPiggyBank[msg.sender] = address(piggyBank);
        isValidPiggyBank[address(piggyBank)] = true;
        allPiggyBanks.push(address(piggyBank));

        // Handle referral rewards
        if (_referrer != address(0) && referralRewardRate > 0 && creationFee > 0) {
            uint256 referralReward = (creationFee * referralRewardRate) / 10000;
            referralRewards[_referrer] += referralReward;
            emit ReferralRewardPaid(_referrer, referralReward);
        }

        // Transfer creation fee to treasury
        if (creationFee > 0) {
            (bool sent, ) = payable(treasury).call{value: creationFee}("");
            if (!sent) revert TransferFailed();
            totalFeesCollected += creationFee;
        }

        // Refund excess ETH
        if (msg.value > creationFee) {
            (bool sent, ) = payable(msg.sender).call{value: msg.value - creationFee}("");
            if (!sent) revert TransferFailed();
        }

        factoryStats.totalPiggyBanks++;
        emit PiggyBankCreated(msg.sender, address(piggyBank), _referrer, creationFee);
    }

    /**
     * @dev Batch create piggy banks for multiple users
     * @param _users Array of user addresses
     * @param _referrers Array of referrer addresses
     */
    function batchCreatePiggyBanks(
        address[] calldata _users,
        address[] calldata _referrers
    ) external payable onlyOwner {
        if (_users.length != _referrers.length) revert InvalidAmount();
        
        uint256 totalFee = 0;
        for (uint256 i = 0; i < _users.length; i++) {
            if (userToPiggyBank[_users[i]] == address(0)) {
                uint256 fee = creationFeeRate > 0 ? (msg.value * creationFeeRate) / 10000 : 0;
                totalFee += fee;
                
                AdvancedPiggyBank piggyBank = new AdvancedPiggyBank();
                piggyBank.transferOwnership(_users[i]);
                
                userToPiggyBank[_users[i]] = address(piggyBank);
                isValidPiggyBank[address(piggyBank)] = true;
                allPiggyBanks.push(address(piggyBank));
                
                factoryStats.totalPiggyBanks++;
                emit PiggyBankCreated(_users[i], address(piggyBank), _referrers[i], fee);
            }
        }
        
        emit BatchOperationCompleted(_users.length);
    }

    /**
     * @dev Claim referral rewards
     */
    function claimReferralRewards() external nonReentrant {
        uint256 reward = referralRewards[msg.sender];
        if (reward == 0) revert InvalidAmount();
        
        referralRewards[msg.sender] = 0;
        
        (bool sent, ) = payable(msg.sender).call{value: reward}("");
        if (!sent) revert TransferFailed();
        
        emit ReferralRewardPaid(msg.sender, reward);
    }

    /**
     * @dev Update factory parameters
     */
    function updateFeeRate(uint256 _newFeeRate) external onlyOwner {
        if (_newFeeRate > MAX_FEE_RATE) revert InvalidFeeRate();
        creationFeeRate = _newFeeRate;
        emit FeeRateUpdated(_newFeeRate);
    }

    function updateReferralRate(uint256 _newRate) external onlyOwner {
        if (_newRate > MAX_REFERRAL_RATE) revert InvalidFeeRate();
        referralRewardRate = _newRate;
    }

    function updateTreasury(address _newTreasury) external onlyOwner {
        treasury = _newTreasury;
        emit TreasuryUpdated(_newTreasury);
    }

    /**
     * @dev Emergency functions
     */
    function pause() external onlyOwner {
        _pause();
    }

    function unpause() external onlyOwner {
        _unpause();
    }

    /**
     * @dev View functions
     */
    function getUserPiggyBank(address _user) external view returns (address) {
        return userToPiggyBank[_user];
    }

    function getAllPiggyBanks() external view returns (address[] memory) {
        return allPiggyBanks;
    }

    function getFactoryStats() external view returns (FactoryStats memory) {
        return factoryStats;
    }

    function getReferralRewards(address _user) external view returns (uint256) {
        return referralRewards[_user];
    }

    function getUserStats(address _user) external view returns (uint256) {
        return userStats[_user];
    }

    /**
     * @dev Update factory statistics
     */
    function updateStats(
        uint256 _tvl,
        uint256 _penalties,
        uint256 _activeUsers
    ) external {
        if (!isValidPiggyBank[msg.sender]) revert InvalidPiggyBank();
        
        factoryStats.totalValueLocked = _tvl;
        factoryStats.totalPenalties = _penalties;
        factoryStats.activeUsers = _activeUsers;
    }

    /**
     * @dev Withdraw stuck tokens
     */
    function rescueTokens(address _token, uint256 _amount) external onlyOwner {
        if (_token == address(0)) {
            (bool sent, ) = payable(owner()).call{value: _amount}("");
            if (!sent) revert TransferFailed();
        } else {
            IERC20(_token).safeTransfer(owner(), _amount);
        }
    }

    receive() external payable {}
}
