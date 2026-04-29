import * as pulumi from "@pulumi/pulumi";
import * as awsx from "@pulumi/awsx";
import * as aws from "@pulumi/aws";
import * as awsNative from "@pulumi/aws-native";

export = async () => {
    // Explicit aws provider, pinned to a single version. Pass to AWSX
    // so its internal aws.* resources use this provider instead of
    // spawning a second plugin process at the version awsx was built against.
    const awsp = new aws.Provider("awsp", {
        region: "us-east-1",
        skipCredentialsValidation: true,
        skipMetadataApiCheck: true,
        skipRequestingAccountId: true,
    }, { version: "6.83.3" });

    const vpc = new awsx.ec2.Vpc("repro-vpc", {
        cidrBlock: "10.0.0.0/16",
        availabilityZoneNames: ["us-east-1a", "us-east-1b"],
        natGateways: { strategy: "Single" },
    }, { providers: { aws: awsp } });

    const rawBucket = new aws.s3.Bucket("repro-raw-aws-bucket", {}, { provider: awsp });

    const nativeBucket = new awsNative.s3.Bucket("repro-native-bucket");

    await new Promise<void>(resolve => setTimeout(resolve, 60_000));

    return {
        vpcId: vpc.vpcId,
        rawBucket: rawBucket.id,
        nativeBucket: nativeBucket.id,
    };
};
