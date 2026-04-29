import * as awsx from "@pulumi/awsx";

export = async () => {
    const vpc = new awsx.ec2.Vpc("repro-vpc", {
        cidrBlock: "10.0.0.0/16",
        availabilityZoneNames: ["us-east-1a", "us-east-1b"],
        natGateways: { strategy: "Single" },
    });

    await new Promise<void>(resolve => setTimeout(resolve, 60_000));

    return { vpcId: vpc.vpcId };
};
