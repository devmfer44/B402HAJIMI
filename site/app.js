(() => {
  // --- Config ---
  const NFT_ADDRESS   = "0xYourDeployedContract"; // TODO: ใส่แอดเดรสจริงหลัง deploy
  const PAY_TOKEN     = "0x82Ec31D69b3c289E541b50E30681FD1ACAd24444"; // HAJIMI
  const BSC_CHAIN_ID  = 56;
  const RPC_BSC       = "https://bsc-dataseed.binance.org/";

  // ABIs
  const ERC20_ABI = [
    "function approve(address,uint256) returns (bool)",
    "function allowance(address,address) view returns (uint256)"
  ];
  const NFT_ABI = [
    "function pricePerNFT() view returns (uint256)",
    "function paused() view returns (bool)",
    "function mint(uint256 qty)",
    "function totalMinted() view returns (uint256)",
    "function maxSupply() view returns (uint256)"
  ];

  // UI refs
  const $ = (id) => document.getElementById(id);
  const connectBtn = $("connectBtn");
  const approveBtn = $("approveBtn");
  const mintBtn    = $("mintBtn");
  const b402Btn    = $("b402Btn");
  const qtyEl      = $("qty");
  const viewContract = $("viewContract");
  viewContract.href = `https://bscscan.com/address/${NFT_ADDRESS}`;

  // --- Web3Modal (supports MetaMask, Rainbow, Trust etc.) ---
  let web3Modal, externalProvider, provider, signer, user, erc20, nft;

  const providerOptions = {
    walletconnect: {
      package: window.WalletConnectProvider.default,
      options: {
        rpc: { [BSC_CHAIN_ID]: RPC_BSC },
        chainId: BSC_CHAIN_ID,
        projectId: "b402-demo-" + Math.random().toString(16).slice(2) // dummy id for v2 shim
      }
    }
    // injected provider (MetaMask) is supported by default
  };
  web3Modal = new window.Web3Modal.default({
    cacheProvider: false,
    providerOptions,
    theme: "dark"
  });

  async function ensureContracts() {
    erc20 = new ethers.Contract(PAY_TOKEN, ERC20_ABI, signer);
    nft   = new ethers.Contract(NFT_ADDRESS, NFT_ABI, signer);
  }

  async function refreshSupply() {
    try {
      const [minted, cap] = await Promise.all([nft.totalMinted(), nft.maxSupply()]);
      $("supply").textContent = `${minted.toString()}/${cap.toString()} NFT`;
    } catch (e) { console.warn(e); }
  }

  async function connect() {
    try {
      externalProvider = await web3Modal.connect();
      provider = new ethers.providers.Web3Provider(externalProvider);
      signer   = provider.getSigner();
      user     = await signer.getAddress();

      // switch to BSC if needed
      const net = await provider.getNetwork();
      if (net.chainId !== BSC_CHAIN_ID) {
        try {
          await externalProvider.request({
            method:"wallet_switchEthereumChain",
            params:[{ chainId: "0x"+BSC_CHAIN_ID.toString(16) }]
          });
        } catch (e) {
          // add chain if not present
          await externalProvider.request({
            method:"wallet_addEthereumChain",
            params:[{
              chainId: "0x"+BSC_CHAIN_ID.toString(16),
              chainName: "BNB Smart Chain",
              nativeCurrency: { name: "BNB", symbol: "BNB", decimals: 18 },
              rpcUrls: [RPC_BSC],
              blockExplorerUrls: ["https://bscscan.com"]
            }]
          });
        }
      }

      await ensureContracts();
      connectBtn.textContent = `✅ Connected: ${user.slice(0,6)}...${user.slice(-4)}`;
      await refreshSupply();

      externalProvider.on?.("accountsChanged", () => window.location.reload());
      externalProvider.on?.("chainChanged", () => window.location.reload());
    } catch (e) {
      console.error(e);
      alert("Connect failed. Try another wallet.");
    }
  }

  async function approve() {
    if (!signer) return alert("Connect wallet first");
    let qty = Math.max(1, Math.min(20, parseInt(qtyEl.value||"1",10)));
    const price = await nft.pricePerNFT();
    const need  = price.mul(qty);
    const allow = await erc20.allowance(user, NFT_ADDRESS);
    if (allow.gte(need)) { alert("Already approved enough"); return; }
    const tx = await erc20.approve(NFT_ADDRESS, need);
    await tx.wait();
    alert("Approved!");
  }

  async function mint() {
    if (!signer) return alert("Connect wallet first");
    let qty = Math.max(1, Math.min(20, parseInt(qtyEl.value||"1",10)));
    const tx = await nft.mint(qty);
    await tx.wait();
    alert("Minted!");
    await refreshSupply();
  }

  // ---- b402 client flow (challenge -> sign -> settle -> mint) ----
  async function mintViaB402() {
    if (!signer) return alert("Connect wallet first");
    let qty = Math.max(1, Math.min(20, parseInt(qtyEl.value||"1",10)));

    // 1) Request challenge (HTTP 402)
    const resp = await fetch("/.netlify/functions/b402-mint", {
      method:"POST", headers:{"Content-Type":"application/json"},
      body: JSON.stringify({ qty })
    });

    if (resp.status !== 402) {
      // for some flows facilitator may reply 200 immediately -> mint
      if (resp.ok) {
        const tx = await nft.mint(qty); await tx.wait();
        alert("Minted via b402!");
        return await refreshSupply();
      }
      console.error(await resp.text());
      return alert("b402 error");
    }

    const challenge = await resp.json();
    console.log("b402 challenge:", challenge);

    // 2) Let user sign the challenge (EIP-191)
    const message = `b402-pay:\nasset=${challenge.asset}\namount=${challenge.amount}\nmerchant=${challenge.merchant}\nnonce=${challenge.nonce}\nexpiry=${challenge.expiry}\nchain=${challenge.chain}`;
    const signature = await signer.signMessage(message);
    const address   = await signer.getAddress();

    // 3) Send proof to facilitator through our function
    const settled = await fetch("/.netlify/functions/b402-mint", {
      method:"POST", headers:{"Content-Type":"application/json"},
      body: JSON.stringify({ proof: { challenge, address, signature } })
    });
    if (!settled.ok) {
      console.error(await settled.text());
      return alert("b402 settlement failed");
    }

    // 4) After settlement success -> mint on-chain
    const tx = await nft.mint(qty);
    await tx.wait();
    alert("Minted via b402!");
    await refreshSupply();
  }

  // events
  connectBtn.addEventListener("click", connect);
  approveBtn.addEventListener("click", approve);
  mintBtn.addEventListener("click", mint);
  b402Btn.addEventListener("click", mintViaB402);
})();
