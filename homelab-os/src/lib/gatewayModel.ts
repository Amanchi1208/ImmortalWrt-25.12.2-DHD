// The project originally shipped for the maintainer's BKHD H31XF-N150.
// A missing model means an older snapshot (or an icon-only call), which keeps
// that hardware's established drawing. Real DMI-derived models take priority.
export function isN150GatewayModel(model?: string): boolean {
  const value = (model ?? "").trim();
  if (value === "" || value === "OpenWrt Gateway") return true;
  return /N150|H31XF|BKHD/i.test(value);
}
