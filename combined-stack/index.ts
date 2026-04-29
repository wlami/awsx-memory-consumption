import * as awsx from "@pulumi/awsx";
import * as aws from "@pulumi/aws";
import * as awsNative from "@pulumi/aws-native";

export = async () => {
    const vpc = new awsx.ec2.Vpc("repro-vpc", {
        cidrBlock: "10.0.0.0/16",
        availabilityZoneNames: ["us-east-1a", "us-east-1b"],
        natGateways: { strategy: "Single" },
    });

    const rawBucket = new aws.s3.Bucket("repro-raw-aws-bucket");

    const nativeBucket = new awsNative.s3.Bucket("repro-native-bucket");

    await new Promise<void>(resolve => setTimeout(resolve, 60_000));

    return {
        vpcId: vpc.vpcId,
        rawBucket: rawBucket.id,
        nativeBucket: nativeBucket.id,
    };
};
