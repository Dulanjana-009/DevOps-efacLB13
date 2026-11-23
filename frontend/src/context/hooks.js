import { useContext } from "react";
import { AuthContext } from "./auth-context";
import { LibraryContext, ToastContext } from "./contexts";

export function useAuth() {
  return useContext(AuthContext);
}

export function useLibrary() {
  return useContext(LibraryContext);
}

export function useToast() {
  return useContext(ToastContext);
}
