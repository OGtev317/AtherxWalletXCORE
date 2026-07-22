import React from "react";
import { TokenIcon, TokenProvider } from "thirdweb/react";
import atheraLogo from "../assets/athera-logo.png";
import { arxTokenProviderConfig } from "../thirdweb/atheraThirdweb";

type AtheraARXTokenIconProps = {
  className?: string;
  size?: number;
};

export function AtheraARXTokenIcon({
  className,
  size = 80,
}: AtheraARXTokenIconProps) {
  const logoURL = atheraLogo as string;
  const iconStyle = {
    borderRadius: "9999px",
    height: size,
    objectFit: "contain" as const,
    width: size,
  };

  return (
    <TokenProvider {...arxTokenProviderConfig}>
      <TokenIcon
        alt="AtheraX token logo"
        className={className}
        fallbackComponent={
          <img alt="AtheraX token logo" src={logoURL} style={iconStyle} />
        }
        iconResolver={logoURL}
        style={iconStyle}
      />
    </TokenProvider>
  );
}
