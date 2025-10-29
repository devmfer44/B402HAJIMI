// SPDX-License-Identifier: MIT
pragma solidity ^0.8.23;

/**
 * B402HAJIMI - Fully on-chain SVG Cat PFP
 * - Symbol & Name: B402HAJIMI
 * - 100% of mint fee in ERC20 goes to treasury (no burn)
 * - Defaults: pricePerNFT = 44e18, maxSupply=4020, paused=false, maxPerTx=20
 * - ERC-2981 royalty
 * - ERC-8004-ready agent hooks (agentURI/registry)
 */

import "https://raw.githubusercontent.com/OpenZeppelin/openzeppelin-contracts/v4.9.3/contracts/token/ERC721/ERC721.sol";
import "https://raw.githubusercontent.com/OpenZeppelin/openzeppelin-contracts/v4.9.3/contracts/token/common/ERC2981.sol";
import "https://raw.githubusercontent.com/OpenZeppelin/openzeppelin-contracts/v4.9.3/contracts/access/Ownable.sol";
import "https://raw.githubusercontent.com/OpenZeppelin/openzeppelin-contracts/v4.9.3/contracts/security/ReentrancyGuard.sol";
import "https://raw.githubusercontent.com/OpenZeppelin/openzeppelin-contracts/v4.9.3/contracts/token/ERC20/utils/SafeERC20.sol";
import "https://raw.githubusercontent.com/OpenZeppelin/openzeppelin-contracts/v4.9.3/contracts/token/ERC20/IERC20.sol";
import "https://raw.githubusercontent.com/OpenZeppelin/openzeppelin-contracts/v4.9.3/contracts/utils/Strings.sol";

/** Minimal Base64 (MIT) */
library Base64 {
    bytes internal constant TABLE = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";

    function encode(bytes memory data) internal pure returns (string memory) {
        if (data.length == 0) return "";
        string memory table = string(TABLE);
        uint256 encodedLen = 4 * ((data.length + 2) / 3);
        string memory result = new string(encodedLen + 32);
        assembly {
            mstore(result, encodedLen)
            let tablePtr := add(table, 1)
            let dataPtr := data
            let endPtr := add(dataPtr, mload(data))
            let resultPtr := add(result, 32)

            for {} lt(dataPtr, endPtr) {}
            {
                dataPtr := add(dataPtr, 3)
                let input := mload(dataPtr)

                mstore8(resultPtr, mload(add(tablePtr, and(shr(18, input), 0x3F)))); resultPtr := add(resultPtr, 1)
                mstore8(resultPtr, mload(add(tablePtr, and(shr(12, input), 0x3F)))); resultPtr := add(resultPtr, 1)
                mstore8(resultPtr, mload(add(tablePtr, and(shr(6,  input), 0x3F)))); resultPtr := add(resultPtr, 1)
                mstore8(resultPtr, mload(add(tablePtr, and(input,                0x3F)))); resultPtr := add(resultPtr, 1)
            }

            switch mod(mload(data), 3)
            case 1 { mstore(sub(resultPtr, 2), shl(240, 0x3d3d)) }
            case 2 { mstore(sub(resultPtr, 1), shl(248, 0x3d)) }
        }
        return result;
    }
}

contract B402HAJIMI is ERC721, ERC2981, Ownable, ReentrancyGuard {
    using SafeERC20 for IERC20;
    using Strings for uint256;

    IERC20 public immutable payToken;   // e.g. HAJIMI
    address public treasury;            // dev wallet
    uint256 public pricePerNFT;         // token units (assume 18 decimals)
    uint256 public maxSupply;
    uint256 public totalMinted;
    uint256 public maxPerTx = 20;
    bool public paused = false;

    enum EyeKind { Open, Closed, Slit, Smiling }
    enum MouthKind { Line, Smile, Tongue, Pout }

    struct Cat {
        uint8 bg;
        uint8 fur;
        uint8 eyesColor;
        EyeKind eyesKind;
        uint8 mouthColor;
        MouthKind mouthKind;
        uint32 noseRGB;
        bool set;
    }
    mapping(uint256 => Cat) public cats;

    // ===== ERC-8004 (Lite hooks) =====
    event AgentURISet(uint256 indexed tokenId, string agentURI);
    event AgentRegistrySet(address indexed registry);
    address public agentRegistry;    // Identity registry (ERC-8004 Identity)
    mapping(uint256 => string) private _agentURI; // per-token agent metadata/endpoint

    // palettes
    string[] private BG = ["#0f0f1a","#1a0f14","#0f1a18","#101010","#1b2230","#3a2a1f"];
    string[] private FUR = ["#F2C14E","#E07A5F","#C9ADA7","#8D5524","#F8E9D2"];
    string[] private EYES = ["#1CE5C3","#A3FF7A","#9CC9FF","#FFD166"];
    string[] private MOUTH = ["#333333","#552244","#884444"];

    event Minted(address indexed minter, uint256 qty, uint256 paid);
    event SetPrice(uint256 newPrice);
    event SetPaused(bool paused);
    event SetMaxPerTx(uint256 newMax);
    event SetMaxSupply(uint256 newMaxSupply);
    event SetTreasury(address newTreasury);

    constructor(
        address _payToken,              // 0x82Ec31D69b3c289E541b50E30681FD1ACAd24444
        address _treasury,
        uint96  royaltyFeeBps
    ) ERC721("B402HAJIMI", "B402HAJIMI") {
        require(_payToken != address(0) && _treasury != address(0), "zero addr");
        payToken = IERC20(_payToken);
        treasury = _treasury;
        pricePerNFT = 44 ether;         // 44 HAJIMI (assume 18 decimals)
        maxSupply = 4020;               // fixed initial cap
        _setDefaultRoyalty(_treasury, royaltyFeeBps);
        paused = false;                 // open right after deploy
    }

    // -------- ERC-8004 hooks --------
    function setAgentRegistry(address reg) external onlyOwner {
        agentRegistry = reg;
        emit AgentRegistrySet(reg);
    }
    function setAgentURI(uint256 tokenId, string memory uri) external {
        require(_exists(tokenId), "404");
        require(ownerOf(tokenId) == msg.sender || msg.sender == owner(), "not owner");
        _agentURI[tokenId] = uri;
        emit AgentURISet(tokenId, uri);
    }
    function agentURI(uint256 tokenId) external view returns (string memory) {
        require(_exists(tokenId), "404");
        return _agentURI[tokenId];
    }

    // -------- Mint --------
    function mint(uint256 qty) external nonReentrant {
        require(!paused, "paused");
        require(qty > 0 && qty <= maxPerTx, "qty");
        require(totalMinted + qty <= maxSupply, "sold out");

        uint256 cost = pricePerNFT * qty;
        payToken.safeTransferFrom(msg.sender, treasury, cost); // 100% to dev

        for (uint256 i = 0; i < qty; i++) {
            uint256 tokenId = ++totalMinted;
            _safeMint(msg.sender, tokenId);
            _assignTraits(tokenId, _seed(msg.sender, tokenId));
        }
        emit Minted(msg.sender, qty, cost);
    }

    // -------- Helpers --------
    function _seed(address minter, uint256 tokenId) internal view returns (bytes32) {
        return keccak256(abi.encodePacked(minter, tokenId, blockhash(block.number - 1), address(this)));
    }

    function _assignTraits(uint256 tokenId, bytes32 seed) internal {
        Cat storage c = cats[tokenId];
        c.bg         = uint8(uint256(seed) % BG.length);
        c.fur        = uint8((uint256(seed) >> 16) % FUR.length);
        c.eyesColor  = uint8((uint256(seed) >> 32) % EYES.length);
        c.eyesKind   = EyeKind(uint8((uint256(seed) >> 40) % 4));
        c.mouthColor = uint8((uint256(seed) >> 48) % MOUTH.length);
        c.mouthKind  = MouthKind(uint8((uint256(seed) >> 56) % 4));
        uint256 rgb  = (uint256(seed) >> 64) & 0xFFFFFF;
        if (rgb == 0) rgb = 0x00C2A8;
        c.noseRGB    = uint32(rgb);
        c.set        = true;
    }

    function tokenURI(uint256 tokenId) public view override returns (string memory) {
        require(_exists(tokenId), "404");
        Cat memory c = cats[tokenId];
        require(c.set, "not set");

        string memory svg = _renderSVG(c);
        string memory attrs = string(
            abi.encodePacked(
                '[{"trait_type":"Background","value":"', _bgName(c.bg), '"},',
                '{"trait_type":"Fur","value":"', _furName(c.fur), '"},',
                '{"trait_type":"Eyes Color","value":"', _eyesColorName(c.eyesColor), '"},',
                '{"trait_type":"Eyes","value":"', _eyesKindName(c.eyesKind), '"},',
                '{"trait_type":"Mouth Color","value":"', _mouthColorName(c.mouthColor), '"},',
                '{"trait_type":"Mouth","value":"', _mouthKindName(c.mouthKind), '"},',
                '{"trait_type":"Nose","value":"#', _hexColor(c.noseRGB), '"}]'
            )
        );

        string memory json = string(
            abi.encodePacked(
                '{"name":"B402HAJIMI #', tokenId.toString(),
                '","description":"Fully on-chain SVG Cat PFP on BNB Smart Chain. ERC-8004-ready agent hooks (agentURI/registry). 100% of mint paid to developer treasury via HAJIMI token.","attributes":',
                attrs,
                ',"image":"data:image/svg+xml;base64,', Base64.encode(bytes(svg)), '"}'
            )
        );

        return string(abi.encodePacked("data:application/json;base64,", Base64.encode(bytes(json))));
    }

    function _renderSVG(Cat memory c) internal view returns (string memory) {
        string memory bg = BG[c.bg];
        string memory fur = FUR[c.fur];
        string memory eyeColor = EYES[c.eyesColor];
        string memory mouthColor = MOUTH[c.mouthColor];
        string memory noseHex = _hexColor(c.noseRGB);

        string memory eyes;
        if (c.eyesKind == EyeKind.Open) {
            eyes = string(
                abi.encodePacked(
                    '<circle cx="80" cy="85" r="8" fill="', eyeColor, '"/>',
                    '<circle cx="120" cy="85" r="8" fill="', eyeColor, '"/>',
                    '<circle cx="80" cy="85" r="4" fill="#111"/>',
                    '<circle cx="120" cy="85" r="4" fill="#111"/>'
                )
            );
        } else if (c.eyesKind == EyeKind.Closed) {
            eyes = string(
                abi.encodePacked(
                    '<line x1="74" y1="85" x2="86" y2="85" stroke="', eyeColor, '" stroke-width="3" stroke-linecap="round"/>',
                    '<line x1="114" y1="85" x2="126" y2="85" stroke="', eyeColor, '" stroke-width="3" stroke-linecap="round"/>'
                )
            );
        } else if (c.eyesKind == EyeKind.Slit) {
            eyes = string(
                abi.encodePacked(
                    '<rect x="76" y="83" width="8" height="4" rx="2" fill="', eyeColor, '"/>',
                    '<rect x="116" y="83" width="8" height="4" rx="2" fill="', eyeColor, '"/>'
                )
            );
        } else {
            eyes = string(
                abi.encodePacked(
                    '<path d="M70 85 q10 -8 20 0" stroke="', eyeColor, '" stroke-width="4" fill="none" stroke-linecap="round"/>',
                    '<path d="M110 85 q10 -8 20 0" stroke="', eyeColor, '" stroke-width="4" fill="none" stroke-linecap="round"/>'
                )
            );
        }

        string memory mouth;
        if (c.mouthKind == MouthKind.Line) {
            mouth = string(abi.encodePacked('<line x1="95" y1="115" x2="105" y2="115" stroke="', mouthColor, '" stroke-width="2" stroke-linecap="round"/>'));
        } else if (c.mouthKind == MouthKind.Smile) {
            mouth = string(abi.encodePacked('<path d="M95 115 q5 5 10 0" stroke="', mouthColor, '" stroke-width="2" fill="none" stroke-linecap="round"/>'));
        } else if (c.mouthKind == MouthKind.Tongue) {
            mouth = string(
                abi.encodePacked(
                    '<path d="M92 112 q8 8 16 0" stroke="', mouthColor, '" stroke-width="2" fill="none" stroke-linecap="round"/>',
                    '<path d="M100 106 v6" stroke="', mouthColor, '" stroke-width="2"/>',
                    '<path d="M96 112 q4 6 8 0" fill="#E63946"/>'
                )
            );
        } else {
            mouth = string(abi.encodePacked('<path d="M95 115 q5 -5 10 0" stroke="', mouthColor, '" stroke-width="2" fill="none" stroke-linecap="round"/>'));
        }

        return string(
            abi.encodePacked(
                '<svg xmlns="http://www.w3.org/2000/svg" width="200" height="200" shape-rendering="crispEdges">',
                '<rect width="100%" height="100%" fill="', bg, '"/>',
                '<path d="M60 50 L80 20 L90 55 Z" fill="', fur, '"/>',
                '<path d="M110 55 L120 20 L140 50 Z" fill="', fur, '"/>',
                '<rect x="50" y="55" width="100" height="90" rx="28" fill="', fur, '"/>',
                eyes,
                '<path d="M95 100 L105 100 L100 105 Z" fill="#', noseHex, '"/>',
                mouth,
                '</svg>'
            )
        );
    }

    // --- label helpers ---
    function _bgName(uint8 i) internal view returns (string memory) {
        string[6] memory n = ["Midnight","Wine","Teal","Graphite","Navy","Cocoa"];
        if (i < n.length) return n[i];
        return string(abi.encodePacked("BG#", Strings.toString(i)));
    }
    function _furName(uint8 i) internal pure returns (string memory) {
        string[5] memory n = ["Golden","Ginger","Gray","Brown","Cream"];
        if (i < n.length) return n[i];
        return string(abi.encodePacked("Fur#", Strings.toString(i)));
    }
    function _eyesColorName(uint8 i) internal pure returns (string memory) {
        string[4] memory n = ["Mint","Lime","Sky","Amber"];
        if (i < n.length) return n[i];
        return string(abi.encodePacked("EyesColor#", Strings.toString(i)));
    }
    function _mouthColorName(uint8 i) internal pure returns (string memory) {
        string[3] memory n = ["Dark","Plum","Brick"];
        if (i < n.length) return n[i];
        return string(abi.encodePacked("MouthColor#", Strings.toString(i)));
    }

    function supportsInterface(bytes4 iid) public view override(ERC721, ERC2981) returns (bool) {
        return super.supportsInterface(iid);
    }
}
