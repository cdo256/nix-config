{
  services.nginx = {
    enable = true;
    virtualHosts."octocurious.com" = {
      enableACME = true;
      forceSSL = true;
      root = "/var/www/octocurious";
      
      locations."/" = {
        tryFiles = "$uri $uri/ $uri.html =404";
      };
    };
  };
  security.acme = {
    acceptTerms = true;
    defaults.email = "christina@octocurious.com";
  };
  systemd.tmpfiles.rules = [
    "d /var/www/octocurious 2750 cdo nginx -"
  ];
  networking.firewall.allowedTCPPorts = [ 80 443 ];
}
