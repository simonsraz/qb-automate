#!/bin/sh
docker exec n8n-n8n-1 sh -c 'grep -n -A 82 "function getSendMessageBody" /home/node/.n8n/nodes/node_modules/n8n-nodes-wasenderapi/dist/nodes/WasenderApi/WasenderApi.node.js'