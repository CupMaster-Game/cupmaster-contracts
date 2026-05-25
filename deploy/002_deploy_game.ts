import { HardhatRuntimeEnvironment } from 'hardhat/types';
import { DeployFunction } from 'hardhat-deploy/types';

const func: DeployFunction = async function (hre: HardhatRuntimeEnvironment) {
  const { deployments, getNamedAccounts, ethers } = hre;
  const { deployer } = await getNamedAccounts();

  const seed = ethers.utils.solidityKeccak256(['string'], ['CupMasterGame-Celo']);
  console.log('seed', seed);

  await deployments.deploy('CupMasterGame', {
    contract: 'CupMasterGame',
    from: deployer,
    args: [deployer, seed],
    log: true,
    autoMine: true,
  });
};

export default func;
func.id = 'deploy_cupmaster_game';
func.tags = ['CupMasterGame'];
