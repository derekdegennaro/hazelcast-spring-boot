// package com.example.hazelcast.config;

// import com.hazelcast.config.Config;
// import com.hazelcast.config.JoinConfig;
// import com.hazelcast.config.NetworkConfig;
// import com.hazelcast.config.TcpIpConfig;
// import org.springframework.beans.factory.annotation.Value;
// import org.springframework.context.annotation.Bean;
// import org.springframework.context.annotation.Configuration;
// import com.hazelcast.core.Hazelcast;
// import com.hazelcast.core.HazelcastInstance;

// import java.util.Arrays;

// @Configuration
// public class HazelcastConfig {

//     @Value("${hazelcast.members:127.0.0.1}")
//     private String members;

//     /**
//      * Discovery provider to use:
//      * tcp-ip — static member list via HAZELCAST_MEMBERS (local / Docker Compose)
//      * aws — ECS task discovery via hazelcast-aws plugin (Fargate)
//      */
//     @Value("${hazelcast.discovery.provider:tcp-ip}")
//     private String discoveryProvider;

//     @Value("${hazelcast.aws.region:us-east-1}")
//     private String awsRegion;

//     @Bean
//     public Config hazelcastMemberConfig() {
//         Config config = new Config();
//         config.setClusterName("spring-boot-cluster");

//         NetworkConfig networkConfig = config.getNetworkConfig();
//         networkConfig.setPort(5701);
//         networkConfig.setPortAutoIncrement(false);

//         JoinConfig joinConfig = networkConfig.getJoin();
//         joinConfig.getMulticastConfig().setEnabled(false);

//         if ("aws".equalsIgnoreCase(discoveryProvider)) {
//             joinConfig.getTcpIpConfig().setEnabled(false);
//             joinConfig.getAwsConfig()
//                     .setEnabled(true)
//                     .setProperty("region", awsRegion);
//         } else {
//             TcpIpConfig tcpIpConfig = joinConfig.getTcpIpConfig();
//             tcpIpConfig.setEnabled(true);
//             Arrays.stream(members.split(","))
//                     .map(String::trim)
//                     .forEach(tcpIpConfig::addMember);
//         }

//         return config;
//     }

//     @Bean(destroyMethod = "shutdown")
//     public HazelcastInstance hazelcastInstance(Config config) {
//         return Hazelcast.newHazelcastInstance(config);
//     }
// }
