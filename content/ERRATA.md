# Differences from the source guides

Changes made on purpose while turning the two PDFs into lessons.

## All the Way Down (operating systems)

Levels 0 to 20 of the guide became 38 short lessons. The text is shortened throughout; details moved behind "Go deeper" or were left out.

| Where | In the guide | In the app |
|---|---|---|
| Level 4, figure | "Swap the Layer" for the network part | Points to the networking pack. The guide refers to a title that doesn't exist. |
| Level 3, buffered writes | Gives the 49 trips in the table | Asked as a question instead |
| Level 6, interleaving table | A fixed table: 7, 7, 8, 8 | The thread lab, starting from the same 7 |
| Level 6, deadlock | Locks A and B, threads 1 and 2 | Locks m and n, threads A and B, to match the lab |

## Every Layer (networking)

The 26 chapters became 84 short lessons. The text is shortened throughout; details moved behind "Go deeper" or were left out.

| Chapter | In the book | In the app |
|---|---|---|
| 14 | The retransmission timer code uses `max(200, srtt + 4 * rttvar)` as "Linux" | The safety margin is at least 200 ms, so the timeout is never below SRTT + 200 ms. Not checked against the kernel source. |
| 18 | "Always has forward secrecy, except for 0-RTT data" | Resumption with a pre-shared key alone is named as an exception too |
| 25 | Fast retransmit makes two runs "four to six times quicker" | "Between 2 and 6.5 times" for all three runs (2.0, 6.5 and 4.3) |
| 26 | The Finished message is given as 74 bytes, but frame 16 in the capture is 80 | The size isn't mentioned |
| 26 | "Each costs at least one round trip", which conflicts with the 0-RTT column | Only says that each step waits for the one before |
