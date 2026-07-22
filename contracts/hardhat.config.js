import hardhatEthers from '@nomicfoundation/hardhat-ethers';

const deployerKey = process.env.DEPLOYER_PRIVATE_KEY || '';

export default {
  plugins: [hardhatEthers],
  solidity: {
    version: '0.8.24',
    settings: {
      optimizer: { enabled: true, runs: 200 },
      viaIR: true
    }
  },
  paths: {
    sources: './src',
    artifacts: './artifacts',
    cache: './cache'
  },
  networks: {
    athera: {
      type: 'http',
      url: 'http://127.0.0.1:9650/ext/bc/LEJHppkiGCMMrTyH8y6CGSuWaB6g3ZN6TVqJ9WUrTwwUNiz6N/rpc',
      chainId: 1517,
      accounts: deployerKey ? [deployerKey] : []
    }
  }
};
