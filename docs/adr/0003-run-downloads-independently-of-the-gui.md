# Run downloads independently of the GUI

A background download service owns the active queue and aria2c process so transfers survive window closure, GUI quit, and GUI crashes. The menu bar item reports status and lets the user reopen the main window or choose **Quit Download Manager**. That command pauses transfers, saves progress, stops the service, and removes the menu bar item. After an explicit shutdown, the extensions leave downloads in the browser until the user reopens the app.

Test window closure, GUI quit, GUI termination, and menu bar shutdown during an active transfer. Verify that reconnecting to the service reflects current progress and that relaunching after shutdown offers to resume saved transfers.
