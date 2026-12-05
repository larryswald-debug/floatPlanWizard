component extends="testbox.system.BaseSpec" output=false {
  function run() {
    describe("Declared return presentation", function() {
      beforeEach(function() {
        variables.model = new fpw.api.v1.ActiveCruiseViewModelService().init("fpw");
        variables.pdf = new fpw.api.api_assets.floatPlanUtils();
        makePublic(model, "loadPlanContext", "contextForTest");
        makePublic(model, "buildFloatPlanInfoSection", "infoForTest");
        makePublic(pdf, "formatDeclaredReturn", "formatForTest");
        // Load just the column structure so every case uses the production view-model contract.
        variables.plan = model.contextForTest(0, 0);
        queryAddRow(plan);
        querySetCell(plan, "departureTZ", "America/Los_Angeles");
      });

      it("prefers a valid saved return zone over the alternate and departure zones", function() {
        checkReturn("2027-01-05 21:35:00", "US/Eastern", "America/Chicago", "America/New_York", "January 5, 2027 at 4:35 PM EST");
      });
      it("uses a valid alternate return zone when the primary is invalid", function() {
        checkReturn("2027-01-01 01:15:00", "Not/A_Timezone", "America/Chicago", "America/Chicago", "December 31, 2026 at 7:15 PM CST");
      });
      it("falls back to explicitly labeled UTC for two unusable saved zones", function() {
        checkReturn("2027-01-01 01:15:00", "", "Not/A_Timezone", "UTC", "January 1, 2027 at 1:15 AM UTC");
        checkReturn("2027-01-01 01:15:00", "", "", "UTC", "January 1, 2027 at 1:15 AM UTC");
      });
      it("recognizes the stored zero offset", function() {
        checkReturn("2027-01-01 01:15:00", "+00:00", "America/Chicago", "UTC", "January 1, 2027 at 1:15 AM UTC");
      });
      it("renders each side of the spring daylight-saving change from UTC", function() {
        checkReturn("2027-03-14 06:59:00", "America/New_York", "", "America/New_York", "March 14, 2027 at 1:59 AM EST");
        checkReturn("2027-03-14 07:01:00", "America/New_York", "", "America/New_York", "March 14, 2027 at 3:01 AM EDT");
      });
      it("distinguishes the two instants in the autumn repeated hour", function() {
        checkReturn("2027-11-07 05:30:00", "America/New_York", "", "America/New_York", "November 7, 2027 at 1:30 AM EDT");
        checkReturn("2027-11-07 06:30:00", "America/New_York", "", "America/New_York", "November 7, 2027 at 1:30 AM EST");
      });
      it("leaves a missing instant unavailable", function() {
        checkReturn("", "America/New_York", "", "America/New_York", "Unavailable");
      });
    });
  }

  private void function checkReturn(required string instant, required string primaryZone, required string alternateZone, required string expectedZone, required string expectedLabel) {
    querySetCell(plan, "returnTimeUtcRaw", instant);
    querySetCell(plan, "returnTZ", primaryZone);
    querySetCell(plan, "returnTimezone", alternateZone);
    var info = model.infoForTest(plan);
    expect(info.departure.timezone).toBe("America/Los_Angeles");
    expect(info.return.scheduledUtc).toBe(instant);
    expect(info.return.timezone).toBe(expectedZone);
    expect(pdf.formatForTest({declaredReturnUtc=instant, returnTZ=primaryZone, returnTimezone=alternateZone})).toBe(expectedLabel);
  }
}

