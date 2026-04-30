package com.example.hazelcast.config;

import com.hazelcast.client.HazelcastClient;
import com.hazelcast.client.config.ClientConfig;
import com.hazelcast.config.Config;
import com.hazelcast.config.JoinConfig;
import com.hazelcast.config.NetworkConfig;
import com.hazelcast.config.TcpIpConfig;
import com.hazelcast.core.HazelcastInstance;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.boot.autoconfigure.condition.ConditionalOnProperty;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;

import java.util.Arrays;

@Configuration
public class HazelcastConfig {

    @Configuration
    @ConditionalOnProperty(name = "hazelcast.mode", havingValue = "member", matchIfMissing = true)
    public static class MemberConfiguration {

        @Value("${hazelcast.members:127.0.0.1}")
        private String members;

        @Value("${hazelcast.discovery.provider:tcp-ip}")
        private String discoveryProvider;

        @Value("${hazelcast.aws.region:us-east-1}")
        private String awsRegion;

        @Bean
        public Config hazelcastMemberConfig() {
            Config config = new Config();
            config.setClusterName("spring-boot-cluster");

            NetworkConfig networkConfig = config.getNetworkConfig();
            networkConfig.setPort(5701);
            networkConfig.setPortAutoIncrement(false);

            JoinConfig joinConfig = networkConfig.getJoin();
            joinConfig.getMulticastConfig().setEnabled(false);

            if ("aws".equalsIgnoreCase(discoveryProvider)) {
                joinConfig.getTcpIpConfig().setEnabled(false);
                joinConfig.getAwsConfig()
                          .setEnabled(true)
                          .setProperty("region", awsRegion);
            } else {
                TcpIpConfig tcpIpConfig = joinConfig.getTcpIpConfig();
                tcpIpConfig.setEnabled(true);
                Arrays.stream(members.split(","))
                      .map(String::trim)
                      .forEach(tcpIpConfig::addMember);
            }

            return config;
        }
    }

    @Configuration
    @ConditionalOnProperty(name = "hazelcast.mode", havingValue = "client")
    public static class ClientConfiguration {

        @Value("${hazelcast.members:127.0.0.1:5701}")
        private String members;

        @Value("${hazelcast.discovery.provider:tcp-ip}")
        private String discoveryProvider;

        @Value("${hazelcast.aws.region:us-east-1}")
        private String awsRegion;

        @Value("${hazelcast.aws.member-service-name:hazelcast-member}")
        private String memberServiceName;

        @Bean
        public HazelcastInstance hazelcastInstance() {
            ClientConfig clientConfig = new ClientConfig();
            clientConfig.setClusterName("spring-boot-cluster");

            if ("aws".equalsIgnoreCase(discoveryProvider)) {
                clientConfig.getNetworkConfig().getAwsConfig()
                            .setEnabled(true)
                            .setProperty("region", awsRegion)
                            .setProperty("service-name", memberServiceName);
            } else {
                Arrays.stream(members.split(","))
                      .map(String::trim)
                      .forEach(clientConfig.getNetworkConfig()::addAddress);
            }

            return HazelcastClient.newHazelcastClient(clientConfig);
        }
    }
}
