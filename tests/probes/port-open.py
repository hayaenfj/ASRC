import sys
import xml.etree.ElementTree as ET

root = ET.parse(sys.argv[1]).getroot()
assert root.find(".//port[@portid='8765']/state").get("state") == "open"
