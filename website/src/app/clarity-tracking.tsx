"use client";

import Clarity from "@microsoft/clarity";
import { useEffect } from "react";

export function ClarityTracking() {
  useEffect(() => {
    if (process.env.NODE_ENV === "production") {
      Clarity.init("zruk8c48lm");
    }
  }, []);

  return null;
}
