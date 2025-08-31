"use client";
import React, { useEffect } from "react";
import { useWallet } from "@/components/WalletProvider";
import Header from "@/components/Header";
import Footer from "@/components/Footer";
import { useRouter, usePathname } from "next/navigation";

export default function AppContainer({
  children,
}: {
  children: React.ReactNode;
}) {
  const { account, isConnecting, error, connectWallet, isInitialLoading } =
    useWallet();
  const router = useRouter();
  const pathname = usePathname();

  useEffect(() => {
    // If wallet is in the process of initial loading, do not perform redirection
    if (isInitialLoading) {
      return;
    }

    // For unauthorized users: always to root page, if not already on it
    if (!account && pathname !== "/" && pathname !== "/about") {
      router.push("/");
    }
    // For authorized users: if on root page, redirect to dashboard
    // if (account && pathname === "/") {
    //   router.push("/dashboard");
    // }
  }, [account, pathname, router, isInitialLoading]);

  return (
    <div className="container mx-auto p-4 lg:max-w-screen-lg flex flex-col min-h-screen">
      <Header
        account={account}
        isConnecting={isConnecting}
        error={error}
        connectWallet={connectWallet}
      />
      <main className="flex-grow flex flex-col">{children}</main>
      <Footer />
    </div>
  );
}