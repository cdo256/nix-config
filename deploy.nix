{
  inputs,
  self,
  ...
}:
{
  # Keep deploy-rs' schema and activation checks part of the normal flake
  # checks, rather than making deployment validation a separate command.
  flake.checks = builtins.mapAttrs (
    system: deployLib: deployLib.deployChecks self.deploy
  ) inputs.deploy-rs.lib;
}
