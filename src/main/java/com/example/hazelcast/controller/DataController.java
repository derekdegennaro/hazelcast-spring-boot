package com.example.hazelcast.controller;

import com.hazelcast.cluster.Cluster;
import com.hazelcast.cluster.Member;
import com.hazelcast.core.HazelcastInstance;

import org.springframework.beans.factory.annotation.Value;
import org.springframework.web.bind.annotation.*;

import java.util.HashMap;
import java.util.List;
import java.util.Map;
import java.util.stream.Collectors;

@RestController
@RequestMapping("/api")
public class DataController {

    @Value("${hazelcast.mode:member}")
    private String mode;

    private static final String MAP_NAME = "shared-data";

    private final HazelcastInstance hazelcastInstance;

    public DataController(HazelcastInstance hazelcastInstance) {
        this.hazelcastInstance = hazelcastInstance;
    }

    @PutMapping("/data/{key}")
    public Map<String, String> put(@PathVariable String key, @RequestBody String value) {
        try {
            hazelcastInstance.getMap(MAP_NAME).put(key, value);
        } catch (Exception e) {
            e.printStackTrace();
        }
        return Map.of("key", key, "value", value, "storedBy", localAddress());
    }

    @GetMapping("/data/{key}")
    public Map<String, Object> get(@PathVariable String key) {
        Object value = hazelcastInstance.getMap(MAP_NAME).get(key);
        Map<String, Object> result = new HashMap<>();
        result.put("key", key);
        result.put("value", value);
        result.put("respondedBy", localAddress());
        return result;
    }

    @GetMapping("/data")
    public Map<String, Object> getAll() {
        Map<String, Object> result = new HashMap<>();
        result.put("data", new HashMap<>(hazelcastInstance.getMap(MAP_NAME)));
        result.put("respondedBy", localAddress());
        return result;
    }

    @DeleteMapping("/data/{key}")
    public Map<String, String> delete(@PathVariable String key) {
        hazelcastInstance.getMap(MAP_NAME).remove(key);
        return Map.of("deleted", key, "by", localAddress());
    }

    @GetMapping("/cluster")
    public Map<String, Object> clusterInfo() {
        Cluster cluster = hazelcastInstance.getCluster();
        List<String> memberAddresses = cluster.getMembers().stream()
                .map(m -> m.getAddress().toString())
                .collect(Collectors.toList());

        Map<String, Object> response = new HashMap<>();
        response.put("clusterName", hazelcastInstance.getConfig().getClusterName());
        response.put("members", memberAddresses);
        response.put("memberCount", memberAddresses.size());

        if ("member".compareTo(mode) == 0) {
            Member localMember = cluster.getLocalMember();
            if (localMember != null) {
                response.put("localMember", localMember.getAddress().toString());
            } else {
                response.put("clientId", hazelcastInstance.getLocalEndpoint().getUuid().toString());
            }
        }

        return response;
    }

    private String localAddress() {
        if ("client".compareTo(mode) == 0) {
            return "client:" + hazelcastInstance.getLocalEndpoint().getUuid().toString();
        }
        Member localMember = hazelcastInstance.getCluster().getLocalMember();
        if (localMember != null) {
            return localMember.getAddress().toString();
        }
        return "unknown";
    }
}
