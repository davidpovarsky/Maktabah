export type BoardValue = string | number | boolean | null | BoardValue[] | { [key: string]: BoardValue };
export interface BoardElement {
  id: string;
  kind: string;
  x: number;
  y: number;
  width: number;
  height: number;
  rotation: number;
  properties: Record<string, BoardValue>;
  extensions: Record<string, BoardValue>;
  [key: string]: BoardValue;
}
export interface BoardDocument {
  schemaVersion: 1;
  id: string;
  accountID: string;
  workspaceID: string;
  ownerID: string;
  revision: number;
  elements: BoardElement[];
  extensions: Record<string, BoardValue>;
  [key: string]: BoardValue;
}
export interface BoardOperation {
  operationID: string;
  boardID: string;
  expectedRevision: number;
  upsert: BoardElement[];
  remove: string[];
}
export interface BoardAsset {
  hash: string;
  mimeType: "image/png" | "image/jpeg";
  data: string; // base64, resolved separately through the authorized asset API
}
