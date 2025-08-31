const { ethers } = require("hardhat");

async function main() {
  console.log("Deploying VeriDocRegistry contract to Sepolia...");
  
  // Get contract factory
  const VeriDocRegistry = await ethers.getContractFactory("VeriDocRegistry");
  
  console.log("Deploying contract...");
  const registry = await VeriDocRegistry.deploy();
  
  await registry.waitForDeployment();
  
  const contractAddress = await registry.getAddress();
  console.log("✅ VeriDocRegistry deployed at address:", contractAddress);
  
  // Save contract address
  const fs = require('fs');
  const contractConfig = {
    sepolia: {
      registry: contractAddress,
      chainId: 11155111,
    }
  };
  
  fs.writeFileSync(
    './contract-addresses.json', 
    JSON.stringify(contractConfig, null, 2)
  );
  
  console.log("📝 Contract address saved to contract-addresses.json");
  
  // Wait for several blocks before verification
  if (process.env.ETHERSCAN_API_KEY) {
    console.log("⏳ Waiting for blocks for verification...");
    await registry.deploymentTransaction().wait(5);
    
    console.log("🔍 Verifying contract on Etherscan...");
    try {
      await hre.run("verify:verify", {
        address: contractAddress,
        constructorArguments: [],
      });
      console.log("✅ Contract verified!");
    } catch (error) {
      console.log("❌ Verification error:", error.message);
    }
  }
  
  console.log("\n📋 Integration information:");
  console.log("Contract address:", contractAddress);
  console.log("Network: Sepolia");
  console.log("Chain ID: 11155111");
}

main()
  .then(() => process.exit(0))
  .catch((error) => {
    console.error("❌ Deployment error:", error);
    process.exit(1);
  });