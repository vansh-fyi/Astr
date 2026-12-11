qwen review failed or returned empty output. stderr:

+----------------- Qwen OAuth Device Authorization ------------------+
|                                                                    |
| Please visit the following URL in your browser to authorize:       |
|                                                                    |
| [device authorization URL removed] |
|                                                                    |
| Waiting for authorization to complete...                           |
|                                                                    |
+--------------------------------------------------------------------+


Diagnosis: qwen ran with no effort argument, so the reviewer CLI's own configuration applied and exited with status 1.
