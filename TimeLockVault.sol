// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

/**
 * @title TimeLockVault
 * @dev Universal time-locked asset storage with NFT receipts
 *
 * Features:
 * - Lock any ERC-20 token or native currency
 * - Customizable lock duration
 * - Beneficiary/inheritance system with grace period
 * - NFT receipt for each deposit (proof of ownership)
 * - Extend lock periods
 * - Emergency beneficiary access after grace period
 *
 * Use Cases:
 * - Savings vaults
 * - Vesting schedules
 * - Inheritance planning
 * - Time-locked escrow
 * - Asset protection
 */

interface IERC20 {
    function balanceOf(address account) external view returns (uint256);
    function transfer(address to, uint256 value) external returns (bool);
    function transferFrom(address from, address to, uint256 value) external returns (bool);
    function decimals() external view returns (uint8);
    function symbol() external view returns (string memory);
}

contract TimeLockVault {
    // Default beneficiary for unclaimed deposits (configurable)
    address public defaultBeneficiary;
    address public owner;

    // NFT Receipt Counter
    uint256 private _nextTokenId = 1;

    // Struct to hold each deposit
    struct Deposit {
        uint256 amount;
        uint256 unlockTime;
        uint256 beneficiaryUnlockTime;
        bool withdrawn;
        address token;              // address(0) = native currency
        uint256 nftTokenId;
        string tokenSymbol;
        uint8 tokenDecimals;
    }

    // NFT Receipt Data
    struct NFTReceipt {
        address depositor;
        uint256 depositId;
        uint256 mintTime;
        bool redeemed;
    }

    // Storage
    mapping(address => Deposit[]) public deposits;
    mapping(address => address) public beneficiaries;
    mapping(uint256 => NFTReceipt) public nftReceipts;
    mapping(uint256 => address) public nftOwners;
    mapping(address => uint256) public nftBalances;
    mapping(uint256 => address) public nftApprovals;
    mapping(address => mapping(address => bool)) public nftOperatorApprovals;

    // Events
    event Locked(
        address indexed user,
        uint256 amount,
        uint256 unlockTime,
        uint256 beneficiaryUnlockTime,
        uint256 depositId,
        address indexed token,
        uint256 nftTokenId
    );

    event Withdrawn(
        address indexed user,
        uint256 amount,
        uint256 depositId,
        uint256 nftTokenId
    );

    event BeneficiaryWithdrawn(
        address indexed depositor,
        address indexed beneficiary,
        uint256 amount,
        uint256 depositId,
        uint256 nftTokenId
    );

    event LockExtended(
        address indexed user,
        uint256 depositId,
        uint256 newUnlockTime,
        uint256 newBeneficiaryUnlockTime
    );

    event BeneficiarySet(
        address indexed user,
        address indexed beneficiary
    );

    // ERC-721 Events
    event Transfer(address indexed from, address indexed to, uint256 indexed tokenId);
    event Approval(address indexed owner, address indexed approved, uint256 indexed tokenId);
    event ApprovalForAll(address indexed owner, address indexed operator, bool approved);

    constructor(address _defaultBeneficiary) {
        owner = msg.sender;
        defaultBeneficiary = _defaultBeneficiary != address(0) ? _defaultBeneficiary : msg.sender;
    }

    // ============================================
    // BENEFICIARY MANAGEMENT
    // ============================================

    /**
     * @dev Set beneficiary who can claim after grace period
     * @param beneficiary Address of beneficiary (inheritance recipient)
     */
    function setBeneficiary(address beneficiary) public {
        beneficiaries[msg.sender] = beneficiary;
        emit BeneficiarySet(msg.sender, beneficiary);
    }

    /**
     * @dev Get beneficiary for a user (returns default if not set)
     */
    function getBeneficiary(address user) public view returns(address) {
        address beneficiary = beneficiaries[user];
        return beneficiary == address(0) ? defaultBeneficiary : beneficiary;
    }

    // ============================================
    // UNIVERSAL LOCK FUNCTION
    // ============================================

    /**
     * @dev Lock any asset - native currency or ERC-20 tokens
     * @param token Address of token to lock (use address(0) for native currency)
     * @param amount Amount to lock (ignored for native, use msg.value)
     * @param lockDuration Duration in seconds
     * @param gracePeriodDays Days after unlock before beneficiary can claim
     *
     * Examples:
     *   Lock ETH:  lock(address(0), 0, duration, grace) + send ETH
     *   Lock USDC: approve first, then lock(usdcAddress, amount, duration, grace)
     */
    function lock(
        address token,
        uint256 amount,
        uint256 lockDuration,
        uint256 gracePeriodDays
    ) public payable {
        require(lockDuration >= 3600, "Min 1 hour");
        require(gracePeriodDays >= 1 && gracePeriodDays <= 365, "Grace: 1-365 days");

        uint256 actualAmount;
        string memory tokenSymbol;
        uint8 tokenDecimals;

        // Handle native currency
        if (token == address(0)) {
            require(msg.value > 0, "Must send currency");
            actualAmount = msg.value;
            tokenSymbol = "ETH"; // Generic, adjust for your chain
            tokenDecimals = 18;
        }
        // Handle ERC-20 tokens
        else {
            require(amount > 0, "Amount must be > 0");
            require(msg.value == 0, "Don't send ETH for token locks");

            // Get token metadata with fallbacks
            try IERC20(token).symbol() returns (string memory s) {
                tokenSymbol = s;
            } catch {
                tokenSymbol = "TOKEN";
            }
            try IERC20(token).decimals() returns (uint8 d) {
                tokenDecimals = d;
            } catch {
                tokenDecimals = 18;
            }

            // Transfer tokens from user (requires prior approval)
            require(
                IERC20(token).transferFrom(msg.sender, address(this), amount),
                "Transfer failed"
            );
            actualAmount = amount;
        }

        // Calculate unlock times
        uint256 unlockTime = block.timestamp + lockDuration;
        uint256 beneficiaryUnlockTime = unlockTime + (gracePeriodDays * 1 days);

        // Mint NFT receipt
        uint256 nftTokenId = _mintNFT(msg.sender, deposits[msg.sender].length);

        // Store deposit
        deposits[msg.sender].push(Deposit({
            amount: actualAmount,
            unlockTime: unlockTime,
            beneficiaryUnlockTime: beneficiaryUnlockTime,
            withdrawn: false,
            token: token,
            nftTokenId: nftTokenId,
            tokenSymbol: tokenSymbol,
            tokenDecimals: tokenDecimals
        }));

        uint256 depositId = deposits[msg.sender].length - 1;

        emit Locked(msg.sender, actualAmount, unlockTime, beneficiaryUnlockTime, depositId, token, nftTokenId);
    }

    // ============================================
    // WITHDRAWAL FUNCTIONS
    // ============================================

    /**
     * @dev Withdraw your locked funds after unlock time
     */
    function withdraw(uint256 depositId) public {
        require(depositId < deposits[msg.sender].length, "Invalid deposit");

        Deposit storage deposit = deposits[msg.sender][depositId];

        require(!deposit.withdrawn, "Already withdrawn");
        require(block.timestamp >= deposit.unlockTime, "Still locked");
        require(deposit.amount > 0, "No funds");

        // Update state before transfer (reentrancy protection)
        deposit.withdrawn = true;
        uint256 amountToSend = deposit.amount;
        address tokenAddress = deposit.token;
        uint256 nftTokenId = deposit.nftTokenId;

        // Burn NFT receipt
        _redeemNFT(nftTokenId);

        // Transfer funds
        _transferOut(tokenAddress, msg.sender, amountToSend);

        emit Withdrawn(msg.sender, amountToSend, depositId, nftTokenId);
    }

    /**
     * @dev Withdraw as beneficiary after grace period expires
     * @param depositor Original depositor address
     * @param depositId Deposit ID to withdraw
     */
    function withdrawAsBeneficiary(address depositor, uint256 depositId) public {
        require(depositId < deposits[depositor].length, "Invalid deposit");

        Deposit storage deposit = deposits[depositor][depositId];
        address beneficiary = getBeneficiary(depositor);

        require(msg.sender == beneficiary, "Not beneficiary");
        require(!deposit.withdrawn, "Already withdrawn");
        require(block.timestamp >= deposit.beneficiaryUnlockTime, "Grace period active");
        require(deposit.amount > 0, "No funds");

        // Update state before transfer
        deposit.withdrawn = true;
        uint256 amountToSend = deposit.amount;
        address tokenAddress = deposit.token;
        uint256 nftTokenId = deposit.nftTokenId;

        // Burn NFT receipt
        _redeemNFT(nftTokenId);

        // Transfer to beneficiary
        _transferOut(tokenAddress, beneficiary, amountToSend);

        emit BeneficiaryWithdrawn(depositor, beneficiary, amountToSend, depositId, nftTokenId);
    }

    /**
     * @dev Extend lock period (can only extend, not shorten)
     */
    function extendLock(uint256 depositId, uint256 additionalTime, uint256 newGracePeriodDays) public {
        require(depositId < deposits[msg.sender].length, "Invalid deposit");
        require(additionalTime > 0, "Must extend time");
        require(newGracePeriodDays >= 1 && newGracePeriodDays <= 365, "Grace: 1-365 days");

        Deposit storage deposit = deposits[msg.sender][depositId];
        require(!deposit.withdrawn, "Already withdrawn");

        uint256 newUnlockTime = deposit.unlockTime + additionalTime;
        uint256 newBeneficiaryUnlockTime = newUnlockTime + (newGracePeriodDays * 1 days);

        deposit.unlockTime = newUnlockTime;
        deposit.beneficiaryUnlockTime = newBeneficiaryUnlockTime;

        emit LockExtended(msg.sender, depositId, newUnlockTime, newBeneficiaryUnlockTime);
    }

    // ============================================
    // INTERNAL TRANSFER HELPER
    // ============================================

    function _transferOut(address token, address to, uint256 amount) internal {
        if (token == address(0)) {
            // Transfer native currency
            (bool success, ) = to.call{value: amount}("");
            require(success, "ETH transfer failed");
        } else {
            // Transfer ERC-20 token
            require(IERC20(token).transfer(to, amount), "Token transfer failed");
        }
    }

    // ============================================
    // NFT RECEIPT SYSTEM (Simplified ERC-721)
    // ============================================

    function _mintNFT(address to, uint256 depositId) internal returns (uint256) {
        uint256 tokenId = _nextTokenId++;

        nftOwners[tokenId] = to;
        nftBalances[to]++;
        nftReceipts[tokenId] = NFTReceipt({
            depositor: to,
            depositId: depositId,
            mintTime: block.timestamp,
            redeemed: false
        });

        emit Transfer(address(0), to, tokenId);
        return tokenId;
    }

    function _redeemNFT(uint256 tokenId) internal {
        address owner = nftOwners[tokenId];
        require(owner != address(0), "NFT doesn't exist");

        nftReceipts[tokenId].redeemed = true;
        nftBalances[owner]--;
        delete nftOwners[tokenId];
        delete nftApprovals[tokenId];

        emit Transfer(owner, address(0), tokenId);
    }

    // Basic ERC-721 view functions
    function ownerOf(uint256 tokenId) public view returns (address) {
        address owner = nftOwners[tokenId];
        require(owner != address(0), "Token doesn't exist");
        return owner;
    }

    function balanceOf(address owner) public view returns (uint256) {
        require(owner != address(0), "Invalid address");
        return nftBalances[owner];
    }

    // ============================================
    // VIEW FUNCTIONS
    // ============================================

    function getDeposit(address user, uint256 depositId) public view returns (Deposit memory) {
        require(depositId < deposits[user].length, "Invalid deposit");
        return deposits[user][depositId];
    }

    function getDepositCount(address user) public view returns (uint256) {
        return deposits[user].length;
    }

    function getAllDeposits(address user) public view returns (Deposit[] memory) {
        return deposits[user];
    }

    function getActiveDeposits(address user) public view returns (Deposit[] memory) {
        uint256 count = 0;
        for (uint256 i = 0; i < deposits[user].length; i++) {
            if (!deposits[user][i].withdrawn) {
                count++;
            }
        }

        Deposit[] memory active = new Deposit[](count);
        uint256 index = 0;
        for (uint256 i = 0; i < deposits[user].length; i++) {
            if (!deposits[user][i].withdrawn) {
                active[index] = deposits[user][i];
                index++;
            }
        }
        return active;
    }

    function getTotalValueLocked(address token) public view returns (uint256) {
        // Note: This is a simplified version - real implementation would
        // need to iterate through all users (gas-intensive)
        // Better to track in an external indexer
        return address(this).balance; // Only shows native currency
    }
}
