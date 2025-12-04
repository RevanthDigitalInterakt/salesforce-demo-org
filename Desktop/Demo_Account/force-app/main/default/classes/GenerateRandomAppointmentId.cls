public class GenerateRandomAppointmentId {

    // This method is exposed to Flow
    @InvocableMethod(label='Generate Random Appointment ID')
    public static List<OutputWrapper> generate(List<InputWrapper> inputs) {
        // Only 1 item expected in Flow; generate one random ID
        Integer randomId = (Integer)(Math.random() * 900000) + 100000;
        List<OutputWrapper> results = new List<OutputWrapper>();
        results.add(new OutputWrapper(String.valueOf(randomId)));
        return results;
    }

    public class InputWrapper {
        @InvocableVariable
        public String dummyInput;  // Required to satisfy Flow input requirement (can be blank)
    }

    public class OutputWrapper {
        @InvocableVariable(label='Appointment ID')
        public String appointmentId;

        public OutputWrapper(String id) {
            this.appointmentId = id;
        }
    }
}