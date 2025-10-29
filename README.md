# B402HAJIMI Starter (b402 + ERC-8004)

## Deploy สัญญาผ่าน Remix
- เปิด Remix → สร้างไฟล์ `contracts/B402HAJIMI.sol` แล้ววางโค้ดนี้
- Compiler: 0.8.23
- Deploy & Run → Injected Provider (BSC)
- Constructor:
  - `_payToken` = 0x82Ec31D69b3c289E541b50E30681FD1ACAd24444
  - `_treasury` = กระเป๋า developer
  - `royaltyFeeBps` เช่น 500
- สัญญาตั้งค่าเริ่มต้น: `pricePerNFT = 44e18`, `maxSupply=4020`, `paused=false`, `maxPerTx=20`

## หน้าเว็บ Mint
- แก้ `site/app.js` → `NFT_ADDRESS = "0x..."` เป็นแอดเดรสสัญญาจริง
- ปุ่ม Approve/Mint รองรับ qty สูงสุด 20 และแสดง `totalMinted/maxSupply`

## b402 Facilitator (จริง)
- ตั้ง Environment Variables ใน Netlify:
  - FACILITATOR_URL = https://facilitator.b402.ai
  - MERCHANT_ID = B402HAJIMI
  - ASSET = 0x82Ec31D69b3c289E541b50E30681FD1ACAd24444
  - PRICE_PER_NFT = 44000000000000000000
  - CHAIN = BNB
  - EXPIRY_SEC = 600
- ฟังก์ชัน: `/.netlify/functions/b402-mint`
  - POST `{ qty }` → **HTTP 402** + challenge
  - POST `{ proof }` → forward ไป Facilitator และคืนผล 200

> อ่านเพิ่ม: Official Facilitator URL และแนวคิด (b402 docs).

## ERC-8004 (Lite hooks ในสัญญา)
- `setAgentRegistry(address)` → ระบุ Identity registry
- `setAgentURI(tokenId, uri)`, `agentURI(tokenId)` → ผูกข้อมูล Agent ต่อ NFT
- ภายหลังสามารถเพิ่ม Reputation/Validation registry ตามมาตรฐานได้

## Deploy เว็บขึ้น Netlify
- New site from Git → Publish directory = `site` → Functions dir = `netlify/functions`
- หรือ Drag&Drop เฉพาะ `site/` (จะไม่มี Functions)

Good luck 🚀
