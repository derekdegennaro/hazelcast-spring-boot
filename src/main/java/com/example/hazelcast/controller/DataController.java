package com.example.hazelcast.controller;

import com.hazelcast.core.HazelcastInstance;
import com.hazelcast.cluster.Cluster;
import org.springframework.web.bind.annotation.*;

import java.util.HashMap;
import java.util.List;
import java.util.Map;
import java.util.stream.Collectors;

@RestController
@RequestMapping("/api")
public class DataController {

    private static final String MAP_NAME = "shared-data";

    private final HazelcastInstance hazelcastInstance;

    public DataController(HazelcastInstance hazelcastInstance) {
        this.hazelcastInstance = hazelcastInstance;
    }

    @PutMapping("/data/{key}")
    public Map<String, String> put(@PathVariable String key, @RequestBody String value) {
        hazelcastInstance.getMap(MAP_NAME).put(key, value);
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

        return Map.of(
                "clusterName", hazelcastInstance.getConfig().getClusterName(),
                "members", memberAddresses,
                "memberCount", memberAddresses.size(),
                "localMember", localAddress()
        );
    }

    private String localAddress() {
        return hazelcastInstance.getCluster().getLocalMember().getAddress().toString();
    }
}
