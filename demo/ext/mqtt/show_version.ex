include ext/mqtt/paho_mqtt.e

sequence ver = MQTTClient_getVersionInfo()
for i = 1 to length(ver) do
	printf(1, "%s: %s\n", {ver[i][1], ver[i][2]})
end for
