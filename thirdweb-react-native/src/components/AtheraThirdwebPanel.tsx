import React, { useMemo, useState } from "react";
import { Alert, Pressable, StyleSheet, Text, TextInput, View } from "react-native";
import {
  ConnectButton,
  ThirdwebProvider,
  useActiveAccount,
  useSendTransaction,
} from "thirdweb/react-native";
import {
  prepareARXMarketplacePayment,
  prepareARXPurchase,
  prepareMarketplacePostUploadFee,
  thirdwebClient,
} from "../thirdweb/atheraThirdweb";
import { AtheraARXTokenIcon } from "./AtheraARXTokenIcon";

type AtheraThirdwebPanelProps = {
  payoutWallet: string;
  serviceARXAmount: string;
  onMarketplacePaymentSent?: (transactionHash: string) => void;
  onPostUploadFeeSent?: (transactionHash: string) => void;
  onARXPurchaseSent?: (transactionHash: string) => void;
};

export function AtheraThirdwebRoot(props: AtheraThirdwebPanelProps) {
  return (
    <ThirdwebProvider>
      <AtheraThirdwebPanel {...props} />
    </ThirdwebProvider>
  );
}

function AtheraThirdwebPanel({
  payoutWallet,
  serviceARXAmount,
  onMarketplacePaymentSent,
  onPostUploadFeeSent,
  onARXPurchaseSent,
}: AtheraThirdwebPanelProps) {
  const account = useActiveAccount();
  const { mutateAsync: sendTransaction, isPending } = useSendTransaction();
  const [waaxAmount, setWAAXAmount] = useState("1");

  const connectedAddress = useMemo(() => {
    if (!account?.address) {
      return "No wallet connected";
    }
    return `${account.address.slice(0, 6)}...${account.address.slice(-4)}`;
  }, [account?.address]);

  async function runTransaction(transaction: any, onSent?: (transactionHash: string) => void) {
    try {
      const result = await sendTransaction(transaction);
      onSent?.(result.transactionHash);
    } catch (error) {
      const message = error instanceof Error ? error.message : "Transaction failed.";
      Alert.alert("Transaction failed", message);
    }
  }

  return (
    <View style={styles.container}>
      <View style={styles.headerRow}>
        <AtheraARXTokenIcon />
        <View style={styles.headerText}>
          <Text style={styles.title}>AtheraX ARX</Text>
          <Text style={styles.status}>{connectedAddress}</Text>
        </View>
      </View>

      <ConnectButton client={thirdwebClient} />

      <TextInput
        value={waaxAmount}
        onChangeText={setWAAXAmount}
        keyboardType="decimal-pad"
        placeholder="WAAX amount"
        placeholderTextColor="#7c838d"
        style={styles.input}
      />

      <ActionButton
        title={`Buy ARX with ${waaxAmount || "0"} WAAX`}
        disabled={!account || isPending || !waaxAmount}
        onPress={() =>
          runTransaction(
            prepareARXPurchase({ waaxAmount }),
            onARXPurchaseSent,
          )
        }
      />

      <ActionButton
        title={`Pay ${serviceARXAmount} ARX`}
        disabled={!account || isPending || !serviceARXAmount || !payoutWallet}
        onPress={() =>
          runTransaction(
            prepareARXMarketplacePayment({ payoutWallet, arxAmount: serviceARXAmount }),
            onMarketplacePaymentSent,
          )
        }
      />

      <ActionButton
        title="Pay 0.01 WAAX Post Fee"
        disabled={!account || isPending}
        onPress={() =>
          runTransaction(
            prepareMarketplacePostUploadFee(),
            onPostUploadFeeSent,
          )
        }
      />
    </View>
  );
}

function ActionButton({
  title,
  disabled,
  onPress,
}: {
  title: string;
  disabled: boolean;
  onPress: () => void;
}) {
  return (
    <Pressable
      accessibilityRole="button"
      disabled={disabled}
      onPress={onPress}
      style={[styles.button, disabled && styles.buttonDisabled]}
    >
      <Text style={styles.buttonText}>{title}</Text>
    </Pressable>
  );
}

const styles = StyleSheet.create({
  container: {
    backgroundColor: "#13171c",
    borderColor: "rgba(255,255,255,0.08)",
    borderRadius: 8,
    borderWidth: 1,
    gap: 12,
    padding: 16,
  },
  headerRow: {
    alignItems: "center",
    flexDirection: "row",
    gap: 12,
  },
  headerText: {
    flex: 1,
    gap: 4,
  },
  title: {
    color: "#ffffff",
    fontSize: 20,
    fontWeight: "700",
  },
  status: {
    color: "#aab2bd",
    fontFamily: "Menlo",
    fontSize: 13,
  },
  input: {
    backgroundColor: "#1c2128",
    borderRadius: 8,
    color: "#ffffff",
    fontSize: 18,
    fontWeight: "600",
    padding: 13,
  },
  button: {
    alignItems: "center",
    backgroundColor: "#3de8ba",
    borderRadius: 8,
    minHeight: 44,
    justifyContent: "center",
    paddingHorizontal: 12,
  },
  buttonDisabled: {
    opacity: 0.45,
  },
  buttonText: {
    color: "#090b0e",
    fontSize: 16,
    fontWeight: "700",
  },
});
