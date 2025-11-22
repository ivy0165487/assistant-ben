var exec = require('cordova/exec');

var Ben = {
  startListening: function(success, error) {
    exec(success, error, 'BenPlugin', 'startListening', []);
  },
  stopListening: function(success, error) {
    exec(success, error, 'BenPlugin', 'stopListening', []);
  }
};

module.exports = Ben;
