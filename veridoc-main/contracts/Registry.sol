// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "@openzeppelin/contracts/utils/ReentrancyGuard.sol";

/**
 * @title VeriDocRegistry
 * @dev Gas-optimized contract for VeriDoc system
 * Stores only critical data: IDs, hashes, signatures
 * All files and metadata in S3, client-side encryption
 */
contract VeriDocRegistry is ReentrancyGuard {
    
    // Packed document structure (gas savings)
    struct Document {
        bytes32 documentHash;        // Keccak256 document hash
        address owner;               // Document owner
        uint32 createdAt;           // Creation timestamp
        uint32 expiresAt;           // Signature expiration time (0 = forever)
        uint16 requiredSignatures;  // Number of required signatures
        uint16 currentSignatures;   // Current number of signatures
        bool isPublic;              // Public or private
        bool isCompleted;           // Whether all signatures are received
    }
    
    // Signature structure (EIP-712)
    struct Signature {
        address signer;             // Signer address
        bytes32 signatureHash;      // EIP-712 signature hash from MetaMask
        uint32 signedAt;           // Signing timestamp
    }
    
    // Document counter (auto-increment)
    uint256 private _documentIdCounter;
    
    // Main mappings
    mapping(uint256 => Document) public documents;
    mapping(uint256 => mapping(uint256 => Signature)) public signatures; // documentId => signatureIndex => Signature
    mapping(uint256 => mapping(address => bool)) public hasSignedDocument; // documentId => signer => signed
    mapping(uint256 => mapping(address => bool)) public isInvitedToSign; // documentId => signer => invited
    mapping(uint256 => mapping(address => string)) public encryptedKeysForSigners; // documentId => signer => encryptedKey
    
    // Private documents: read access
    mapping(uint256 => mapping(address => bool)) public hasReadAccess; // documentId => user => hasAccess
    
    // Fast search
    mapping(bytes32 => uint256) public hashToDocumentId; // hash => document ID
    mapping(address => uint256[]) public userOwnedDocuments; // owner => documents
    mapping(address => uint256[]) public userInvitedDocuments; // invited => documents
    
    // Events
    event DocumentCreated(
        uint256 indexed documentId,
        bytes32 indexed documentHash,
        address indexed owner,
        bool isPublic,
        uint16 requiredSignatures,
        uint32 expiresAt
    );
    
    event SignatureInvited(
        uint256 indexed documentId,
        address indexed signer,
        uint32 invitedAt
    );
    
    event DocumentSigned(
        uint256 indexed documentId,
        address indexed signer,
        bytes32 signatureHash,
        uint32 signedAt,
        uint16 currentSignatures
    );
    
    event DocumentCompleted(
        uint256 indexed documentId,
        uint16 totalSignatures,
        uint32 completedAt
    );
    
    event ReadAccessGranted(
        uint256 indexed documentId,
        address indexed user,
        address indexed grantedBy
    );
    
    event ReadAccessRevoked(
        uint256 indexed documentId,
        address indexed user,
        address indexed revokedBy
    );
    
    /**
     * @dev Creates a new document
     * @param documentHash Keccak256 document hash
     * @param isPublic Public or private document
     * @param expiresAt Signature expiration time (0 = no limit)
     * @param signers Array of invited signer addresses
     * @param encryptedKeys Array of encrypted keys for each signer
     * @param accessUsers Array of addresses with access to private document
     * @return documentId ID of created document
     */
    function createDocument(
        bytes32 documentHash,
        bool isPublic,
        uint32 expiresAt,
        address[] calldata signers,
        string[] calldata encryptedKeys,
        address[] calldata accessUsers
    ) external nonReentrant returns (uint256) {
        require(documentHash != bytes32(0), "Invalid document hash");
        require(hashToDocumentId[documentHash] == 0, "Document already exists");
        require(signers.length > 0, "At least one signer required");
        require(signers.length == encryptedKeys.length, "Signers and keys length mismatch");
        require(signers.length <= type(uint16).max, "Too many signers");
        require(expiresAt == 0 || expiresAt > block.timestamp, "Invalid expiration time");
        
        // Check signer uniqueness and that owner doesn't invite themselves
        for (uint256 i = 0; i < signers.length; i++) {
            require(signers[i] != address(0), "Invalid signer address");
            require(signers[i] != msg.sender, "Cannot invite yourself to sign");
            require(bytes(encryptedKeys[i]).length > 0, "Invalid encrypted key");
            
            // Check signer uniqueness
            for (uint256 j = i + 1; j < signers.length; j++) {
                require(signers[i] != signers[j], "Duplicate signer");
            }
        }
        
        _documentIdCounter++;
        uint256 documentId = _documentIdCounter;
        
        // Create document
        documents[documentId] = Document({
            documentHash: documentHash,
            owner: msg.sender,
            createdAt: uint32(block.timestamp),
            expiresAt: expiresAt,
            requiredSignatures: uint16(signers.length),
            currentSignatures: 0,
            isPublic: isPublic,
            isCompleted: false
        });
        
        // Link hash to ID
        hashToDocumentId[documentHash] = documentId;
        
        // Add to owner's document list
        userOwnedDocuments[msg.sender].push(documentId);
        
        // Invite signers and save encrypted keys
        for (uint256 i = 0; i < signers.length; i++) {
            isInvitedToSign[documentId][signers[i]] = true;
            encryptedKeysForSigners[documentId][signers[i]] = encryptedKeys[i];
            userInvitedDocuments[signers[i]].push(documentId);
            
            emit SignatureInvited(documentId, signers[i], uint32(block.timestamp));
        }
        
        // For private documents, set read access
        if (!isPublic) {
            // Owner always has access
            hasReadAccess[documentId][msg.sender] = true;
            
            // All signers have read access
            for (uint256 i = 0; i < signers.length; i++) {
                hasReadAccess[documentId][signers[i]] = true;
            }
            
            // Add additional users with access
            for (uint256 i = 0; i < accessUsers.length; i++) {
                require(accessUsers[i] != address(0), "Invalid access user address");
                hasReadAccess[documentId][accessUsers[i]] = true;
                
                emit ReadAccessGranted(documentId, accessUsers[i], msg.sender);
            }
        }
        
        emit DocumentCreated(
            documentId,
            documentHash,
            msg.sender,
            isPublic,
            uint16(signers.length),
            expiresAt
        );
        
        return documentId;
    }
    
    /**
     * @dev Signs document (MetaMask returns base64)
     * @param documentId Document ID
     * @param signatureBase64 Signature in base64 format from MetaMask
     */
    function signDocument(
        uint256 documentId,
        string calldata signatureBase64
    ) external nonReentrant {
        require(_documentExists(documentId), "Document does not exist");
        require(isInvitedToSign[documentId][msg.sender], "Not invited to sign");
        require(!hasSignedDocument[documentId][msg.sender], "Already signed");
        require(bytes(signatureBase64).length > 0, "Invalid signature");
        
        // Convert base64 signature to hash for storage
        bytes32 signatureHash = keccak256(bytes(signatureBase64));
        
        Document storage doc = documents[documentId];
        require(!doc.isCompleted, "Document already completed");
        require(doc.expiresAt == 0 || doc.expiresAt > block.timestamp, "Signature period expired");
        
        // Add signature
        signatures[documentId][doc.currentSignatures] = Signature({
            signer: msg.sender,
            signatureHash: signatureHash,
            signedAt: uint32(block.timestamp)
        });
        
        hasSignedDocument[documentId][msg.sender] = true;
        doc.currentSignatures++;
        
        emit DocumentSigned(
            documentId,
            msg.sender,
            signatureHash,
            uint32(block.timestamp),
            doc.currentSignatures
        );
        
        // Check document completion
        if (doc.currentSignatures >= doc.requiredSignatures) {
            doc.isCompleted = true;
            emit DocumentCompleted(documentId, doc.currentSignatures, uint32(block.timestamp));
        }
    }
    
    /**
     * @dev Grants read access to private document
     * @param documentId Document ID
     * @param user User
     */
    function grantReadAccess(
        uint256 documentId,
        address user
    ) external {
        require(_documentExists(documentId), "Document does not exist");
        require(documents[documentId].owner == msg.sender, "Only owner can grant access");
        require(!documents[documentId].isPublic, "Cannot grant access to public document");
        require(user != address(0), "Invalid user address");
        require(!hasReadAccess[documentId][user], "User already has access");
        
        hasReadAccess[documentId][user] = true;
        
        emit ReadAccessGranted(documentId, user, msg.sender);
    }
    
    /**
     * @dev Revokes read access to private document
     * @param documentId Document ID
     * @param user User
     */
    function revokeReadAccess(
        uint256 documentId,
        address user
    ) external {
        require(_documentExists(documentId), "Document does not exist");
        require(documents[documentId].owner == msg.sender, "Only owner can revoke access");
        require(!documents[documentId].isPublic, "Cannot revoke access from public document");
        require(user != msg.sender, "Cannot revoke access from owner");
        require(hasReadAccess[documentId][user], "User does not have access");
        
        hasReadAccess[documentId][user] = false;
        
        emit ReadAccessRevoked(documentId, user, msg.sender);
    }
    
    /**
     * @dev Document verification by hash
     * @param documentHash Document hash
     * @return exists Whether document exists
     * @return isCompleted Whether all signatures are received
     * @return owner Document owner
     * @return currentSignatures Current number of signatures
     * @return requiredSignatures Required number of signatures
     */
    function verifyDocumentByHash(
        bytes32 documentHash
    ) external view returns (
        bool exists,
        bool isCompleted,
        address owner,
        uint16 currentSignatures,
        uint16 requiredSignatures
    ) {
        uint256 documentId = hashToDocumentId[documentHash];
        
        if (documentId == 0) {
            return (false, false, address(0), 0, 0);
        }
        
        Document memory doc = documents[documentId];
        return (
            true,
            doc.isCompleted,
            doc.owner,
            doc.currentSignatures,
            doc.requiredSignatures
        );
    }
    
    /**
     * @dev Gets encrypted key for signer
     * @param documentId Document ID
     * @param signer Signer address
     * @return encryptedKey Encrypted key
     */
    function getEncryptedKeyForSigner(
        uint256 documentId,
        address signer
    ) external view returns (string memory encryptedKey) {
        require(_documentExists(documentId), "Document does not exist");
        require(
            isInvitedToSign[documentId][signer] || 
            documents[documentId].owner == msg.sender || 
            signer == msg.sender,
            "Access denied"
        );
        
        return encryptedKeysForSigners[documentId][signer];
    }
    
    /**
     * @dev Gets all document signatures
     * @param documentId Document ID
     * @return signers Array of signer addresses
     * @return signatureHashes Array of signature hashes
     * @return signedTimes Array of signing timestamps
     */
    function getDocumentSignatures(
        uint256 documentId
    ) external view returns (
        address[] memory signers,
        bytes32[] memory signatureHashes,
        uint32[] memory signedTimes
    ) {
        require(_documentExists(documentId), "Document does not exist");
        
        Document memory doc = documents[documentId];
        uint16 count = doc.currentSignatures;
        
        signers = new address[](count);
        signatureHashes = new bytes32[](count);
        signedTimes = new uint32[](count);
        
        for (uint256 i = 0; i < count; i++) {
            Signature memory sig = signatures[documentId][i];
            signers[i] = sig.signer;
            signatureHashes[i] = sig.signatureHash;
            signedTimes[i] = sig.signedAt;
        }
    }
    
    /**
     * @dev Checks document access rights
     * @param documentId Document ID
     * @param user User
     * @return canRead Whether user can read
     * @return canSign Whether user can sign
     * @return isOwner Whether user is owner
     */
    function checkDocumentAccess(
        uint256 documentId,
        address user
    ) external view returns (
        bool canRead,
        bool canSign,
        bool isOwner
    ) {
        if (!_documentExists(documentId)) {
            return (false, false, false);
        }
        
        Document memory doc = documents[documentId];
        
        isOwner = (doc.owner == user);
        canSign = isInvitedToSign[documentId][user] && !hasSignedDocument[documentId][user] && !doc.isCompleted;
        
        if (doc.isPublic) {
            canRead = true;
        } else {
            canRead = hasReadAccess[documentId][user];
        }
    }
    
    /**
     * @dev Gets user documents
     * @param user User address
     * @return ownedDocs Owned documents
     * @return invitedDocs Documents to sign
     */
    function getUserDocuments(
        address user
    ) external view returns (
        uint256[] memory ownedDocs,
        uint256[] memory invitedDocs
    ) {
        return (userOwnedDocuments[user], userInvitedDocuments[user]);
    }
    
    /**
     * @dev Gets document statistics
     * @param documentId Document ID
     * @return doc Document structure
     * @return signaturesCount Number of signatures
     */
    function getDocumentInfo(
        uint256 documentId
    ) external view returns (
        Document memory doc,
        uint16 signaturesCount
    ) {
        require(_documentExists(documentId), "Document does not exist");
        
        doc = documents[documentId];
        signaturesCount = doc.currentSignatures;
    }
    
    /**
     * @dev Gets contract global statistics
     * @return totalDocuments Total number of documents
     * @return totalSignatures Total number of signatures
     */
    function getGlobalStats() external view returns (
        uint256 totalDocuments,
        uint256 totalSignatures
    ) {
        totalDocuments = _documentIdCounter;
        
        // Count total signatures
        for (uint256 i = 1; i <= _documentIdCounter; i++) {
            totalSignatures += documents[i].currentSignatures;
        }
    }
    
    /**
     * @dev Batch document verification by hashes
     * @param documentHashes Array of document hashes
     * @return results Array of verification results
     */
    function batchVerifyDocuments(
        bytes32[] calldata documentHashes
    ) external view returns (
        bool[] memory exists,
        bool[] memory isCompleted
    ) {
        uint256 length = documentHashes.length;
        exists = new bool[](length);
        isCompleted = new bool[](length);
        
        for (uint256 i = 0; i < length; i++) {
            uint256 documentId = hashToDocumentId[documentHashes[i]];
            if (documentId != 0) {
                exists[i] = true;
                isCompleted[i] = documents[documentId].isCompleted;
            }
        }
    }
    
    // Private functions
    
    function _documentExists(uint256 documentId) private view returns (bool) {
        return documentId > 0 && documentId <= _documentIdCounter;
    }
    
    /**
     * @dev Gets total number of documents
     */
    function getTotalDocuments() external view returns (uint256) {
        return _documentIdCounter;
    }
}