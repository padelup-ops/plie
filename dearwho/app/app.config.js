// Completes app.json at build time: the CI passes the build number through BUILD_NUMBER.
module.exports = ({ config }) => ({
  ...config,
  ios: {
    ...config.ios,
    buildNumber: process.env.BUILD_NUMBER || config.ios?.buildNumber || '1',
  },
});
