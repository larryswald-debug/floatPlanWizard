<cfprocessingdirective pageencoding="utf-8">
<cfinclude template="../includes/require_auth.cfm">
<!DOCTYPE html>
<html lang="en">
<head>
    <meta charset="UTF-8">
    <title>Float Plan Wizard</title>
    <meta name="viewport" content="width=device-width, initial-scale=1">

    <cfinclude template="../includes/header_styles.cfm">
    <link rel="stylesheet" href="<cfoutput>#request.fpwBase#</cfoutput>/assets/css/floatplan-wizard.css?v=20260526-cache-bump">
</head>
<body class="wizard-body">

<header class="wizard-header">
    <div class="d-flex justify-content-between align-items-center">
        <div>
            <h1 class="title mb-0">Float Plan Wizard</h1>
            <small>Create or update a float plan in four quick steps.</small>
        </div>
        <div>
            <a href="<cfoutput>#request.fpwBase#</cfoutput>/app/dashboard.cfm" class="btn btn-outline-light btn-sm">Back to Dashboard</a>
        </div>
    </div>
</header>

<main>
    <div id="wizardApp" class="wizard-container" data-contact-step="5" data-total-steps="7">

        <div v-if="isLoading" class="text-center py-5">
            <div class="spinner-border text-primary" role="status"></div>
            <p class="mt-3 mb-0">Loading wizard…</p>
        </div>

        <template v-else>
            <form id="floatplanWizardForm" novalidate @submit.prevent>
                <div class="wizard-steps mb-3">
                <span v-for="n in totalSteps"
                      :key="'step-badge-' + n"
                      class="badge"
                      :class="n === step ? 'bg-primary' : 'bg-secondary'">
                    Step {{ n }}
                </span>
            </div>

            <div v-if="statusMessage" class="alert wizard-alert" :class="statusMessage.ok ? 'alert-success' : 'alert-danger'">
                {{ statusMessage.message }}
            </div>

            <!-- Step 1 -->
            <section v-if="step === 1">
                <div class="d-flex justify-content-between align-items-center mb-3">
                    <h2 class="h5 mb-0">Step 1 – Basics</h2>
                    <button type="button" class="btn btn-primary btn-sm" v-if="step < totalSteps" :disabled="isSaving" @click="nextStep">
                        {{ nextButtonLabel }}
                    </button>
                </div>

                <fieldset v-if="memberNameRequired" class="mb-4" aria-describedby="wizardMemberNameHelp">
                    <legend class="h6">Your name / Sender name</legend>
                    <p id="wizardMemberNameHelp" class="small text-muted">Enter your first or last name so your contacts know who sent this float plan. It will be saved to your profile.</p>
                    <div class="row">
                        <div class="col-sm-6 mb-2">
                            <label class="form-label" for="wizardMemberFirstName">First name</label>
                            <input id="wizardMemberFirstName" ref="memberFirstName" class="form-control" type="text" v-model="memberFirstName" maxlength="45" autocomplete="given-name" :disabled="isSaving" :aria-invalid="memberNameError ? 'true' : 'false'" @input="memberNameError = ''">
                        </div>
                        <div class="col-sm-6 mb-2">
                            <label class="form-label" for="wizardMemberLastName">Last name</label>
                            <input id="wizardMemberLastName" class="form-control" type="text" v-model="memberLastName" maxlength="45" autocomplete="family-name" :disabled="isSaving" :aria-invalid="memberNameError ? 'true' : 'false'" @input="memberNameError = ''">
                        </div>
                    </div>
                    <p v-if="memberNameError" class="text-danger small" role="alert">{{ memberNameError }}</p>
                </fieldset>
                <p v-else class="small mb-3"><strong>Sender:</strong> {{ memberDisplayName }}</p>

                <div class="mb-3">
                    <label class="form-label">Float Plan Name *</label>
                    <input
                        type="text"
                        name="NAME"
                        class="form-control"
                        v-model="fp.FLOATPLAN.NAME"
                        :class="{ 'is-invalid': hasError('NAME') }"
                        :aria-invalid="hasError('NAME') ? 'true' : 'false'"
                        @input="clearFieldError('NAME')" 
                        required
                        />
                        <div class="invalid-feedback" v-if="hasError('NAME')">{{ getError('NAME') }}</div>

                                        </div>

                <div class="mb-3">
                    <label class="form-label">Vessel *</label>
                   <select
                        name="VESSELID"
                        class="form-select"
                        v-model.number="fp.FLOATPLAN.VESSELID"
                        :class="{ 'is-invalid': hasError('VESSELID') }"
                        :aria-invalid="hasError('VESSELID') ? 'true' : 'false'"
                        @change="clearFieldError('VESSELID')"
                        >
                        <option :value="0">Select vessel</option>
                        <option v-for="v in vessels" :key="v.VESSELID" :value="v.VESSELID">
                            {{ v.VESSELNAME }} &mdash; {{ v.HOMEPORT || 'Unknown port' }}
                        </option>
                    </select>
                    <div class="invalid-feedback" v-if="hasError('VESSELID')">{{ getError('VESSELID') }}</div>
                </div>

                <div class="mb-3">
                    <label class="form-label">Operator *</label>
                    <select
                        name="OPERATORID"
                        class="form-select"
                        v-model.number="fp.FLOATPLAN.OPERATORID"
                        :class="{ 'is-invalid': hasError('OPERATORID') }"
                        :aria-invalid="hasError('OPERATORID') ? 'true' : 'false'"
                        @change="clearFieldError('OPERATORID')"
                        >
                        <option :value="0">Select operator</option>
                        <option v-for="o in operators" :key="o.OPERATORID" :value="o.OPERATORID">
                            {{ o.OPERATORNAME }}
                        </option>
                    </select>
                    <div class="invalid-feedback" v-if="hasError('OPERATORID')">{{ getError('OPERATORID') }}</div>
                </div>

                <div class="form-check mb-3">
                    <input class="form-check-input" type="checkbox" id="operatorPfd" v-model="fp.FLOATPLAN.OPERATOR_HAS_PFD">
                    <label class="form-check-label" for="operatorPfd">Operator has PFD</label>
                </div>
            </section>

            <!-- Step 2 -->
            <section v-if="step === 2">
                <div class="d-flex justify-content-between align-items-center mb-3">
                    <h2 class="h5 mb-0">Step 2 – Times & Route</h2>
                    <button type="button" class="btn btn-primary btn-sm" v-if="step < totalSteps" :disabled="isSaving" @click="nextStep">
                        {{ nextButtonLabel }}
                    </button>
                </div>

                <div class="mb-3">
                    <label class="form-label">Departing From *</label>
                    <input
                        type="text"
                        id="departingFrom"
                        name="DEPARTING_FROM"
                        class="form-control"
                        v-model="fp.FLOATPLAN.DEPARTING_FROM"
                        :class="{ 'is-invalid': hasError('DEPARTING_FROM') }"
                        :aria-invalid="hasError('DEPARTING_FROM') ? 'true' : 'false'"
                        @input="clearFieldError('DEPARTING_FROM')"
                        required
                    />
                    <div class="invalid-feedback" v-if="hasError('DEPARTING_FROM')">{{ getError('DEPARTING_FROM') }}</div>
                    </div>
                </div>

                <div class="mb-3">
                    <label class="form-label">Departure Date & Time *</label>
                    <input
                        type="datetime-local"
                        name="DEPARTURE_TIME"
                        class="form-control"
                        v-model="fp.FLOATPLAN.DEPARTURE_TIME"
                        :class="{ 'is-invalid': hasError('DEPARTURE_TIME') }"
                        :aria-invalid="hasError('DEPARTURE_TIME') ? 'true' : 'false'"
                        :disabled="isScheduledDepartureReadOnly"
                        @input="handleDepartureTimingChanged('DEPARTURE_TIME')"
                        />
                    <div class="invalid-feedback" v-if="hasError('DEPARTURE_TIME')">{{ getError('DEPARTURE_TIME') }}</div>
                </div>

                <div class="mb-3">
                    <label class="form-label">Departure Time Zone *</label>
                    <select
                        id="departureTimezone"
                        name="DEPARTURE_TIMEZONE"
                        class="form-select"
                        v-model="fp.FLOATPLAN.DEPARTURE_TIMEZONE"
                        :class="{ 'is-invalid': hasError('DEPARTURE_TIMEZONE') }"
                        :aria-invalid="hasError('DEPARTURE_TIMEZONE') ? 'true' : 'false'"
                        :disabled="isScheduledDepartureReadOnly"
                        @change="handleDepartureTimingChanged('DEPARTURE_TIMEZONE')"
                        required
                    >
                        <option value="">Select time zone</option>
                        <option v-for="tz in timezones" :key="'dep-'+tz" :value="tz">{{ tz }}</option>
                    </select>
                    <div class="invalid-feedback" v-if="hasError('DEPARTURE_TIMEZONE')">{{ getError('DEPARTURE_TIMEZONE') }}</div>
                    <div class="form-text" v-if="isScheduledDepartureReadOnly">Scheduled departure cannot be changed after the trip has started.</div>
                </div>

                <div class="mb-3">
                    <label class="form-label">Returning To *</label>
                     <input
                        type="text"
                        id="returningTo"
                        name="RETURNING_TO"
                        class="form-control"
                        v-model="fp.FLOATPLAN.RETURNING_TO"
                        :class="{ 'is-invalid': hasError('RETURNING_TO') }"
                        :aria-invalid="hasError('RETURNING_TO') ? 'true' : 'false'"
                        @input="clearFieldError('RETURNING_TO')"
                        required
                    />
                    <div class="invalid-feedback" v-if="hasError('RETURNING_TO')">{{ getError('RETURNING_TO') }}</div>

                </div>

                <div class="mb-3">
                    <label class="form-label">Return Date & Time *</label>
                    <input
                        type="datetime-local"
                        name="RETURN_TIME"
                        class="form-control"
                        v-model="fp.FLOATPLAN.RETURN_TIME"
                        :class="{ 'is-invalid': hasError('RETURN_TIME') }"
                        :aria-invalid="hasError('RETURN_TIME') ? 'true' : 'false'"
                        @input="handleReturnTimeInput()"
                        />
                        <div class="invalid-feedback" v-if="hasError('RETURN_TIME')">{{ getError('RETURN_TIME') }}</div>

                </div>

                <div class="mb-3">
                    <label class="form-label">Return Time Zone *</label>
                    <select
                        id="returnTimezone"
                        name="RETURN_TIMEZONE"
                        class="form-select"
                        v-model="fp.FLOATPLAN.RETURN_TIMEZONE"
                        :class="{ 'is-invalid': hasError('RETURN_TIMEZONE') }"
                        :aria-invalid="hasError('RETURN_TIMEZONE') ? 'true' : 'false'"
                        @change="handleReturnTimezoneInput()"
                        required
                    >
                        <option value="">Select time zone</option>
                        <option v-for="tz in timezones" :key="'ret-'+tz" :value="tz">{{ tz }}</option>
                    </select>
                    <div class="invalid-feedback" v-if="hasError('RETURN_TIMEZONE')">{{ getError('RETURN_TIMEZONE') }}</div>
                </div>
            </section>

            <!-- Step 3 -->
            <section v-if="step === 3">
                <div class="d-flex justify-content-between align-items-center mb-3">
                    <h2 class="h5 mb-0">Step 3 – People & Safety</h2>
                    <button type="button" class="btn btn-primary btn-sm" v-if="step < totalSteps" :disabled="isSaving" @click="nextStep">
                        {{ nextButtonLabel }}
                    </button>
                </div>

                <div class="mb-3">
                    <label class="form-label">Email (while underway)</label>
                    <input type="email" class="form-control" v-model="fp.FLOATPLAN.EMAIL">
                </div>

                <div class="mb-3">
                    <label class="form-label">Rescue Authority *</label>
                    <select
                        name="RESCUE_AUTHORITY_SELECTION"
                        class="form-select"
                        v-model.number="selectedRescueCenterId"
                        :class="{ 'is-invalid': hasError('RESCUE_AUTHORITY_SELECTION') }"
                        :aria-invalid="hasError('RESCUE_AUTHORITY_SELECTION') ? 'true' : 'false'"
                        @change="handleRescueCenterSelection($event)"
                        required
                    >
                        <option :value="0">Select a rescue authority</option>
                        <option :value="NA_RESCUE_CENTER_ID">N/A - Call 911</option>
                        <option v-for="center in rescueCenters" :key="'resc-'+center.recId" :value="center.recId">
                            {{ formatRescueCenterLabel(center) }}
                        </option>
                    </select>
                    <div class="invalid-feedback" v-if="hasError('RESCUE_AUTHORITY_SELECTION')">
                        {{ getError('RESCUE_AUTHORITY_SELECTION') }}
                    </div>
                    <div class="form-text">
                        Selecting a rescue center populates the authority name and phone automatically.
                    </div>
                </div>

                <div class="row mb-3">
                    <div class="col-sm-6">
                        <label class="form-label">Food (days/person)</label>
                        <input type="text" class="form-control" v-model="fp.FLOATPLAN.FOOD_DAYS_PER_PERSON">
                    </div>
                    <div class="col-sm-6">
                        <label class="form-label">Water (days/person)</label>
                        <input type="text" class="form-control" v-model="fp.FLOATPLAN.WATER_DAYS_PER_PERSON">
                    </div>
                </div>

                <div class="mb-3">
                    <label class="form-label">Notes</label>
                    <textarea rows="2" class="form-control" v-model="fp.FLOATPLAN.NOTES"></textarea>
                </div>

            </section>

            <!-- Step 4 -->
            <section v-if="step === 4">
                <div class="d-flex justify-content-between align-items-center mb-3">
                    <h2 class="h5 mb-0">Step 4 – Passengers & Crew</h2>
                    <button type="button" class="btn btn-primary btn-sm" v-if="step < totalSteps" :disabled="isSaving" @click="nextStep">
                        {{ nextButtonLabel }}
                    </button>
                </div>
                <p class="small text-muted">Tap to toggle each passenger.</p>
                <div class="list-group">
                    <button
                        v-for="p in passengers"
                        :key="'p-'+p.PASSENGERID"
                        type="button"
                        class="list-group-item list-group-item-action list-group-button"
                        @click="togglePassenger(p)">
                        <span>{{ p.PASSENGERNAME }}</span>
                        <span class="badge" :class="isPassengerSelected(p.PASSENGERID) ? 'bg-success' : 'bg-secondary'">
                            {{ isPassengerSelected(p.PASSENGERID) ? 'Included' : 'Tap to add' }}
                        </span>
                    </button>
                </div>
            </section>

            <!-- Step 5 -->
            <section v-if="step === 5">
                <div class="d-flex justify-content-between align-items-center mb-3">
                    <h2 class="h5 mb-0">Step 5 – Contacts</h2>
                    <button type="button" class="btn btn-primary btn-sm" v-if="step < totalSteps" :disabled="isSaving" @click="nextStep">
                        {{ nextButtonLabel }}
                    </button>
                </div>
                <p class="small text-muted">Tap to include for notifications.</p>
                <div class="invalid-feedback d-block mb-2" v-if="hasError('CONTACTS')">
                    {{ getError('CONTACTS') }}
                </div>
                <div class="list-group">
                    <button
                        v-for="c in contacts"
                        :key="'c-'+c.CONTACTID"
                        type="button"
                        class="list-group-item list-group-item-action list-group-button"
                        @click="toggleContact(c)">
                        <span>{{ c.CONTACTNAME }}</span>
                        <span class="badge" :class="isContactSelected(c.CONTACTID) ? 'bg-success' : 'bg-secondary'">
                            {{ isContactSelected(c.CONTACTID) ? 'Included' : 'Tap to add' }}
                        </span>
                    </button>
                </div>
            </section>

            <!-- Step 6 -->
            <section v-if="step === 6">
                <div class="d-flex justify-content-between align-items-center mb-3">
                    <h2 class="h5 mb-0">Step 6 – Waypoints</h2>
                    <button type="button" class="btn btn-primary btn-sm" v-if="step < totalSteps" :disabled="isSaving" @click="nextStep">
                        {{ nextButtonLabel }}
                    </button>
                </div>

                <h3 class="h6">Waypoints</h3>
                <p class="small text-muted">Tap to include; order is preserved.</p>
                <div class="list-group mb-3">
                    <button
                        v-for="w in waypoints"
                        :key="'w-'+w.WAYPOINTID"
                        type="button"
                        class="list-group-item list-group-item-action list-group-button"
                        @click="toggleWaypoint(w)">
                        <span>{{ w.WAYPOINTNAME }}</span>
                        <span class="badge" :class="isWaypointSelected(w.WAYPOINTID) ? 'bg-success' : 'bg-secondary'">
                            {{ isWaypointSelected(w.WAYPOINTID) ? 'In Route' : 'Tap to add' }}
                        </span>
                    </button>
                </div>
                <div v-if="showPlannedDelays" class="mt-3">
                    <h3 class="h6">Planned delay after arrival</h3>
                    <fieldset v-for="stop in plannedDelayRows" :key="stop.legOrder" class="border rounded p-3 mb-2" :disabled="isSaving">
                        <legend class="float-none w-auto h6 mb-2">Leg {{ stop.legOrder }} · {{ stop.endName }}</legend>
                        <div class="row gx-2">
                            <label v-for="unit in ['days', 'hours', 'minutes']" :key="unit" class="col">
                                <span class="small text-capitalize">{{ unit }}</span>
                                <input type="text" inputmode="numeric" class="form-control form-control-sm" :value="stop[unit]"
                                       :aria-label="'Leg ' + stop.legOrder + ' delay ' + unit"
                                       @input="editPlannedDelay(stop, unit, $event.target.value)">
                            </label>
                        </div>
                        <div v-if="scheduleByLeg[stop.legOrder] && scheduleByLeg[stop.nextLegOrder]" class="small mt-2">
                            <div v-if="scheduleByLeg[stop.legOrder].arrival">Arrival: {{ scheduleByLeg[stop.legOrder].arrival }}</div>
                            <div v-if="scheduleByLeg[stop.nextLegOrder].departure">Next departure: {{ scheduleByLeg[stop.nextLegOrder].departure }}</div>
                        </div>
                    </fieldset>
                    <p v-if="plannedDelayError || scheduleError" class="small text-danger mb-0" role="alert">{{ plannedDelayError || scheduleError }}</p>
                    <p v-else-if="routeReturnSuggestion.isLoading" class="small mb-0" role="status">Updating route times…</p>
                    <p v-else-if="suggestedReturnLabel" class="small mb-0"><strong>Suggested return:</strong> {{ suggestedReturnLabel }}</p>
                </div>
            </section>

            <!-- Step 7 -->
            <section v-if="step === 7">
                <h2 class="h5 mb-3">Step 7 – Review</h2>

                <h3 class="h6">Review</h3>
                <p v-if="memberDisplayName" class="small mb-3"><strong>Sender:</strong> {{ memberDisplayName }}</p>
                <div class="mb-3">
                    <div v-if="pdfPreviewError" class="alert alert-warning small">
                        {{ pdfPreviewError }}
                    </div>
                    <div v-else-if="pdfPreviewLoading" class="text-center py-4">
                        <div class="spinner-border text-primary" role="status"></div>
                        <p class="mt-2 mb-0 small">Generating PDF preview…</p>
                    </div>
                    <div v-else-if="pdfPreviewUrl" class="border rounded fpw-pdf-preview">
                        <iframe
                            :src="pdfPreviewUrl"
                            title="Float plan PDF preview"
                            class="w-100 h-100 fpw-pdf-preview-frame"
                            loading="lazy"></iframe>
                    </div>
                    <div v-else class="alert alert-secondary small mb-0">
                        Save this float plan to generate a PDF preview.
                    </div>
                </div>

                <button type="button" class="btn btn-primary w-100" @click="submitPlan" :disabled="isSaving">
                    {{ isSaving ? 'Saving…' : 'Save Float Plan' }}
                </button>

                <div class="alert alert-info mt-3 mb-2">
                    <h3 class="h6 mb-2">Premium Save &amp; Send</h3>
                    <p class="small mb-2">Includes the Premium float-plan PDF, email delivery, Active Cruise, premium monitoring, and private Trip/Follow access for this exact float plan.</p>
                    <p class="small mb-3">{{ premiumSendAvailabilityMessage }}</p>
                    <button
                        v-if="canSendPremiumFloatPlan"
                        type="button"
                        class="btn btn-primary w-100"
                        @click="submitPlanAndSend"
                        :disabled="isSaving || checkoutBusy">
                        {{ isSaving ? 'Sending...' : (hasCommittedPremiumSend ? 'Show Original Premium Send Result' : 'Premium Save &amp; Send') }}
                    </button>
                    <div v-else class="d-grid gap-2">
                        <button type="button" class="btn btn-primary" @click="startPremiumCheckout('one_trip')" :disabled="isSaving || checkoutBusy || !oneTripCheckoutAvailable">{{ oneTripCheckoutAvailable ? 'Buy One Trip' : 'Buy One Trip Unavailable' }}</button>
                        <button type="button" class="btn btn-outline-primary" @click="startPremiumCheckout('monthly')" :disabled="isSaving || checkoutBusy">Monthly Membership</button>
                        <button type="button" class="btn btn-outline-primary" @click="startPremiumCheckout('yearly')" :disabled="isSaving || checkoutBusy">Annual Membership</button>
                    </div>
                </div>
                <a class="btn btn-outline-secondary w-100 mt-2" href="<cfoutput>#request.fpwBase#</cfoutput>/app/dashboard.cfm?openBasicFloatPlan=1">
                    Basic Save &amp; Send
                </a>
                <p class="small text-muted mt-2 mb-0">Basic Save &amp; Send remains free and uses the separate Basic Float Plan flow. Your saved Draft is not removed.</p>
            </section>

            <div class="wizard-nav">
                <button type="button" class="btn btn-outline-secondary" :disabled="step === 1 || isSaving" @click="prevStep">
                    Back
                </button>
                <button type="button" class="btn btn-primary" v-if="step < totalSteps" :disabled="isSaving" @click="nextStep">
                    {{ nextButtonLabel }}
                </button>
            </div>
            </form>
        </template>

    </div>
</main>

<cfinclude template="../includes/footer_scripts.cfm">

<script src="https://unpkg.com/vue@3/dist/vue.global.prod.js"></script>
<script src="<cfoutput>#request.fpwBase#</cfoutput>/assets/js/app/validate.js"></script>
<script src="<cfoutput>#request.fpwBase#</cfoutput>/assets/js/app/floatplanWizard.js?v=20261205-planned-leg-delays"></script>

</body>
</html>
