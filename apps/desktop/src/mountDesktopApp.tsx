import { StrictMode } from "react";
import { createRoot } from "react-dom/client";
import { ArgyDesktopApp } from "./ArgyDesktopApp";
import "./styles/smoothuiTheme.css";

const rootElement = document.getElementById("root");
if (!rootElement) {
  throw new Error("Root element '#root' was not found.");
}

createRoot(rootElement).render(
  <StrictMode>
    <ArgyDesktopApp />
  </StrictMode>,
);
