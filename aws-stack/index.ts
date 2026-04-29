import * as aws from "@pulumi/aws";

export = async () => {
    const azNames = ["us-east-1a", "us-east-1b"];

    const vpc = new aws.ec2.Vpc("repro-vpc", {
        cidrBlock: "10.0.0.0/16",
        enableDnsHostnames: true,
        enableDnsSupport: true,
    });

    const igw = new aws.ec2.InternetGateway("repro-igw", {
        vpcId: vpc.id,
    });

    const publicSubnets = azNames.map((az, i) =>
        new aws.ec2.Subnet(`repro-public-${i}`, {
            vpcId: vpc.id,
            cidrBlock: `10.0.${i}.0/24`,
            availabilityZone: az,
            mapPublicIpOnLaunch: true,
        }),
    );

    const privateSubnets = azNames.map((az, i) =>
        new aws.ec2.Subnet(`repro-private-${i}`, {
            vpcId: vpc.id,
            cidrBlock: `10.0.${i + 10}.0/24`,
            availabilityZone: az,
        }),
    );

    const eip = new aws.ec2.Eip("repro-nat-eip", { domain: "vpc" });

    const nat = new aws.ec2.NatGateway("repro-nat", {
        allocationId: eip.id,
        subnetId: publicSubnets[0].id,
    });

    const publicRt = new aws.ec2.RouteTable("repro-public-rt", {
        vpcId: vpc.id,
        routes: [{ cidrBlock: "0.0.0.0/0", gatewayId: igw.id }],
    });

    publicSubnets.forEach((s, i) =>
        new aws.ec2.RouteTableAssociation(`repro-public-rta-${i}`, {
            subnetId: s.id,
            routeTableId: publicRt.id,
        }),
    );

    const privateRt = new aws.ec2.RouteTable("repro-private-rt", {
        vpcId: vpc.id,
        routes: [{ cidrBlock: "0.0.0.0/0", natGatewayId: nat.id }],
    });

    privateSubnets.forEach((s, i) =>
        new aws.ec2.RouteTableAssociation(`repro-private-rta-${i}`, {
            subnetId: s.id,
            routeTableId: privateRt.id,
        }),
    );

    await new Promise<void>(resolve => setTimeout(resolve, 60_000));

    return { vpcId: vpc.id };
};
