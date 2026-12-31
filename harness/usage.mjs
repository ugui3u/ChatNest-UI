import { createConnection } from "node:net";

// Fetch call metadata separately so the summary stays small.
export async function readUsage(path, details = false, receipt) {
  const socket = createConnection({ path: receipt ? path + ".reply" : details ? path + ".calls" : path });
  socket.setTimeout(5000, () => socket.destroy(Error("Usage timeout")));
  try {
    if (receipt) socket.write(receipt.toLowerCase() + "\n");
    const chunks = [];
    for await (const chunk of socket) chunks.push(chunk);
    const rows = JSON.parse(Buffer.concat(chunks).toString());
    return rows.map(({ model, start, input, output, cached, measured, calls, incomplete, cost, call }) => {
      const values = { start, input, output, cached, measured, calls, incomplete };
      if (typeof model !== "string" ||
          !Object.values(values).every(x => Number.isSafeInteger(x) && x >= 0) ||
          cached > measured || measured > input || incomplete > calls) throw Error("Invalid usage data");
      if (details) {
        const { id, turn, stage, input, output, cached, write } = call;
        values.call = { id, turn, stage, input, output, cached, write };
      }
      if (!cost) return { model, ...values };
      const { usd, ordinary, read, write, output: generated, subscription, unknown, unsplit, assumed } = cost;
      return { model, ...values, cost: { usd, ordinary, read, write, output: generated,
                                        subscription, unknown, unsplit, assumed } };
    });
  } finally {
    socket.destroy();
  }
}
