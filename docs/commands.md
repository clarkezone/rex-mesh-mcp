# Send a message to an existing Rex pane

Start the gateway with `--allow-pane-input` to enable `send_message`. This is
a one-time choice for the gateway. Every client admitted by its network policy
can then type into reachable Rex panes, including shells. Keep the endpoint
on a private network with access limited to the intended clients.

```sh
rex-mesh-mcp --allow-pane-input
```

Add the same option to the launch command when running under a supervisor.
The gateway exposes only read tools when the option is absent.
Use the installed `rex` executable from the
[required Rex version](../README.md#rex-prerequisite).

1. Find a pane using the existing host and session tools.
2. Capture its output to check whether it is ready for another message.
3. Call `send_message` with `host`, `session_id`, `block_id` and `message`.
   The message accepts a single line of UTF-8 text up to 2048 bytes. The
   gateway hands the text to Rex's `send --submit` on stdin. Rex handles the
   paste and Enter in one operation.
4. Use `capture_pane` again to check the response.

The gateway checks the supplied pane through the host's configured direct
endpoints. It sends once through the endpoint that verified the live pane.
A successful call means Rex accepted the input. Check the pane to see whether
the program submitted the message. Codex can leave the text in its prompt
when bracketed paste is disabled.

The gateway sends at most one message at a time and reports overlapping
attempts as busy. If delivery is uncertain, read the pane before sending
again. If the message is already in the prompt, press Enter there to submit
it without duplicating it.
