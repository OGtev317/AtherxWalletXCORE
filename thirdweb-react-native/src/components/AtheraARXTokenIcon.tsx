import React from "react";
import { Image, StyleSheet, View } from "react-native";
import atheraLogo from "../assets/athera-logo.png";

type AtheraARXTokenIconProps = {
  size?: number;
};

export function AtheraARXTokenIcon({ size = 56 }: AtheraARXTokenIconProps) {
  return (
    <View
      accessibilityLabel="AtheraX token logo"
      accessible
      style={[
        styles.frame,
        {
          width: size,
          height: size,
          borderRadius: size / 2,
        },
      ]}
    >
      <Image
        resizeMode="contain"
        source={atheraLogo}
        style={{
          width: size,
          height: size,
          borderRadius: size / 2,
        }}
      />
    </View>
  );
}

const styles = StyleSheet.create({
  frame: {
    alignItems: "center",
    backgroundColor: "#090b0e",
    borderColor: "rgba(61,232,186,0.28)",
    borderWidth: 1,
    justifyContent: "center",
    overflow: "hidden",
  },
});
