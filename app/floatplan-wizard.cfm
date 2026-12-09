<cfprocessingdirective pageencoding="utf-8">
<cfinclude template="../includes/require_auth.cfm">
<!DOCTYPE html>
<html lang="en">
<head>
    <meta charset="UTF-8">
    <title>Float Plan Wizard</title>
    <meta name="viewport" content="width=device-width, initial-scale=1">

    <cfinclude template="../includes/header_styles.cfm">
    <link rel="stylesheet" href="<cfoutput>#request.fpwBase#</cfoutput>/assets/css/floatplan-itinerary.css?v=20261207-itinerary">
    <link rel="stylesheet" href="<cfoutput>#request.fpwBase#</cfoutput>/assets/css/floatplan-wizard.css?v=20260526-cache-bump">
    <link rel="stylesheet" href="<cfoutput>#request.fpwBase#</cfoutput>/assets/css/floatplan-wiz01.css?v=20261207-wiz04">
</head>
<body class="wizard-body fpw-wiz-reference">
<main class="wiz-overlay">
    <div class="wiz-dialog">
        <header class="wiz-header">
            <div class="wiz-brand-icon"><svg aria-hidden="true" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><circle cx="12" cy="12" r="10"/><path d="m16.2 7.8-2.7 5.7-5.7 2.7 2.7-5.7z"/></svg></div>
            <div>
                <h1 class="wiz-header-title mb-0">Float Plan Wizard</h1>
                <div class="wiz-header-sub">Plan your trip</div>
            </div>
            <a href="<cfoutput>#request.fpwBase#</cfoutput>/app/dashboard.cfm" class="wiz-close" aria-label="Back to Dashboard" title="Back to Dashboard"><svg aria-hidden="true" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><path d="m6 6 12 12M18 6 6 18"/></svg></a>
        </header>
        <div id="wizardApp" class="wiz-app" data-contact-step="5" data-total-steps="7">
            <div v-if="isLoading" class="text-center py-5">
                <div class="spinner-border text-primary" role="status"></div>
                <p class="mt-3 mb-0">Loading wizard…</p>
            </div>
            <form v-else id="floatplanWizardForm" novalidate @submit.prevent>
                <div class="wiz-progress" role="list" aria-label="Step progress" :style="{ '--wiz-steps': totalSteps }">
                    <div v-for="(label, index) in ['Basics', 'Trip Departure', 'People &amp; Safety', 'Passengers &amp; Crew', 'Contacts', 'Trip Itinerary', 'Review']" :key="label" role="listitem" class="wiz-step-item">
                        <button type="button" class="wiz-step"
                                :class="{ 'is-current': step === index + 1, 'is-complete': isStepComplete(index + 1) }"
                                :aria-label="'Step ' + (index + 1) + ': ' + label + (isStepComplete(index + 1) ? ', completed' : '')"
                                :aria-current="step === index + 1 ? 'step' : null"
                                :aria-disabled="!canNavigateToStep(index + 1)" :tabindex="canNavigateToStep(index + 1) ? 0 : -1"
                                @click="goToCompletedStep(index + 1, $event)">
                            <span class="wiz-step-number"><template v-if="isStepComplete(index + 1)"><svg aria-hidden="true" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><path d="m5 12 4 4L19 6"/></svg></template><template v-else>{{ index + 1 }}</template></span>
                            <span class="wiz-step-label">{{ label }}</span>
                            <span class="wiz-step-track" aria-hidden="true"></span>
                        </button>
                    </div>
                </div>
                <transition name="wiz-fade" :css="!!stepMotion" @before-leave="$event.inert = true" @after-enter="stepMotion = 0">
                <div class="wiz-body" :key="step" :inert="!!stepMotion">
                    <div class="wiz-body-inner" :class="{ 'is-compact': step <= 3, 'is-standard': step < totalSteps - 1, 'is-itinerary': step === totalSteps - 1 }">
                        <div v-if="statusMessage" class="alert wizard-alert" :class="statusMessage.ok ? 'alert-success' : 'alert-danger'">
                            {{ statusMessage.message }}
                        </div>
                        <!-- Step 1 -->
                        <section v-if="step === 1" class="wiz-compact">
                            <div class="wiz-intro"><h2 class="wiz-title"><span class="visually-hidden">Step 1 – </span>Basics</h2></div>
                            <button type="button" class="wiz-btn is-primary visually-hidden-focusable" v-if="step < totalSteps" :disabled="isSaving" @click="nextStep">Continue to step {{ step + 1 }}</button>

                            <fieldset v-if="memberNameRequired" class="mb-4" aria-describedby="wizardMemberNameHelp">
                                <legend class="h6">Your name / Sender name</legend>
                                <p id="wizardMemberNameHelp" class="small text-muted">Enter your first or last name so your contacts know who sent this float plan. It will be saved to your profile.</p>
                                <div class="row">
                                    <div class="col-sm-6 mb-2">
                                        <label class="form-label wiz-label" for="wizardMemberFirstName">First name</label>
                                        <input id="wizardMemberFirstName" ref="memberFirstName" class="wiz-control form-control" type="text" v-model="memberFirstName" maxlength="45" autocomplete="given-name" :disabled="isSaving" :aria-invalid="memberNameError ? 'true' : 'false'" @input="memberNameError = ''">
                                    </div>
                                    <div class="col-sm-6 mb-2">
                                        <label class="form-label wiz-label" for="wizardMemberLastName">Last name</label>
                                        <input id="wizardMemberLastName" class="wiz-control form-control" type="text" v-model="memberLastName" maxlength="45" autocomplete="family-name" :disabled="isSaving" :aria-invalid="memberNameError ? 'true' : 'false'" @input="memberNameError = ''">
                                    </div>
                                </div>
                                <p v-if="memberNameError" class="text-danger small" role="alert">{{ memberNameError }}</p>
                            </fieldset>
                            <p v-else class="small mb-3"><strong>Sender:</strong> {{ memberDisplayName }}</p>

                            <div class="mb-3">
                                <label class="form-label wiz-label">Float Plan Name *</label>
                                <input
                                    type="text"
                                    name="NAME"
                                    class="wiz-control form-control"
                                    v-model="fp.FLOATPLAN.NAME"
                                    :class="{ 'is-invalid': hasError('NAME') }"
                                    :aria-invalid="hasError('NAME') ? 'true' : 'false'"
                                    @input="clearFieldError('NAME')"
                                    required
                                    />
                                    <div class="invalid-feedback" v-if="hasError('NAME')">{{ getError('NAME') }}</div>

                                                    </div>

                            <div class="mb-3">
                                <label class="form-label wiz-label">Vessel *</label>
                               <select
                                    name="VESSELID"
                                    class="wiz-control form-select"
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
                                <label class="form-label wiz-label">Operator *</label>
                                <select
                                    name="OPERATORID"
                                    class="wiz-control form-select"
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
                        <section v-if="step === 2" class="wiz-compact">
                            <div class="wiz-intro">
                                <div class="wiz-intro-icon"><svg aria-hidden="true" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><rect x="3" y="5" width="17" height="16" rx="2"/><path d="M16 3v4M8 3v4M3 10h17"/><circle cx="17.5" cy="17.5" r="5.5" fill="#193c43"/><path d="M17.5 14.5v3l2 1"/></svg></div>
                                <h2 class="wiz-title"><span class="visually-hidden">Step 2 – Trip Departure. </span>When are you leaving?</h2>
                                <p class="wiz-subtitle">Set the starting date and time for your trip.</p>
                            </div>
                            <button type="button" class="wiz-btn is-primary visually-hidden-focusable" v-if="step < totalSteps" :disabled="isSaving" @click="nextStep">Continue to step {{ step + 1 }}</button>

                            <div class="wiz-form-grid">
                                <div>
                                    <label class="form-label wiz-label" for="departingFrom">Departing From *</label>
                                    <input
                                        type="text"
                                        id="departingFrom"
                                        name="DEPARTING_FROM"
                                        class="wiz-control form-control"
                                        v-model="fp.FLOATPLAN.DEPARTING_FROM"
                                        :class="{ 'is-invalid': hasError('DEPARTING_FROM') }"
                                        :aria-invalid="hasError('DEPARTING_FROM') ? 'true' : 'false'"
                                        @input="clearFieldError('DEPARTING_FROM')"
                                        required
                                    />
                                    <div class="invalid-feedback" v-if="hasError('DEPARTING_FROM')">{{ getError('DEPARTING_FROM') }}</div>
                                </div>

                                <div>
                                    <label class="form-label wiz-label" for="wizardDepartureTime">Departure Date & Time *</label>
                                    <div class="wiz-field-icon">
                                        <input
                                            type="datetime-local"
                                            id="wizardDepartureTime"
                                            name="DEPARTURE_TIME"
                                            class="wiz-control form-control"
                                            v-model="fp.FLOATPLAN.DEPARTURE_TIME"
                                            :class="{ 'is-invalid': hasError('DEPARTURE_TIME') }"
                                            :aria-invalid="hasError('DEPARTURE_TIME') ? 'true' : 'false'"
                                            :disabled="isScheduledDepartureReadOnly"
                                            @input="handleDepartureTimingChanged('DEPARTURE_TIME')"
                                            />
                                        <svg aria-hidden="true" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><rect x="3" y="5" width="18" height="16" rx="2"/><path d="M16 3v4M8 3v4M3 10h18"/></svg>
                                    </div>
                                    <div class="invalid-feedback d-block" v-if="hasError('DEPARTURE_TIME')">{{ getError('DEPARTURE_TIME') }}</div>
                                </div>

                                <div class="wiz-span-all">
                                    <label class="form-label wiz-label" for="departureTimezone">Departure Time Zone *</label>
                                    <div class="wiz-field-icon">
                                        <select
                                            id="departureTimezone"
                                            name="DEPARTURE_TIMEZONE"
                                            class="wiz-control form-select"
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
                                        <svg aria-hidden="true" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><path d="m6 9 6 6 6-6"/></svg>
                                    </div>
                                    <div class="invalid-feedback d-block" v-if="hasError('DEPARTURE_TIMEZONE')">{{ getError('DEPARTURE_TIMEZONE') }}</div>
                                    <div class="form-text" v-if="isScheduledDepartureReadOnly">Scheduled departure cannot be changed after the trip has started.</div>
                                </div>

                                <div class="wiz-span-all">
                                    <label class="form-label wiz-label" for="returningTo">Returning To *</label>
                                     <input
                                        type="text"
                                        id="returningTo"
                                        name="RETURNING_TO"
                                        class="wiz-control form-control"
                                        v-model="fp.FLOATPLAN.RETURNING_TO"
                                        :class="{ 'is-invalid': hasError('RETURNING_TO') }"
                                        :aria-invalid="hasError('RETURNING_TO') ? 'true' : 'false'"
                                        @input="clearFieldError('RETURNING_TO')"
                                        required
                                    />
                                    <div class="invalid-feedback" v-if="hasError('RETURNING_TO')">{{ getError('RETURNING_TO') }}</div>

                                </div>

                                <div class="mb-3" hidden>
                                    <label class="form-label wiz-label" for="returnTimezone">Return Time Zone *</label>
                                    <select
                                        id="returnTimezone"
                                        name="RETURN_TIMEZONE"
                                        class="wiz-control form-select"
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
                                <div class="wiz-span-all wiz-info"><svg aria-hidden="true" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><circle cx="12" cy="12" r="9"/><path d="M12 11v5M12 7.5h.01"/></svg><span>Your expected return date and time will be finalized when you complete your trip itinerary in Step 6.</span></div>
                            </div>
                        </section>

                        <!-- Step 3 -->
                        <section v-if="step === 3" class="wiz-compact">
                            <div class="wiz-intro"><h2 class="wiz-title"><span class="visually-hidden">Step 3 – </span>People &amp; Safety</h2></div>
                            <button type="button" class="wiz-btn is-primary visually-hidden-focusable" v-if="step < totalSteps" :disabled="isSaving" @click="nextStep">Continue to step {{ step + 1 }}</button>

                            <div class="mb-3">
                                <label class="form-label wiz-label">Email (while underway)</label>
                                <input type="email" class="wiz-control form-control" v-model="fp.FLOATPLAN.EMAIL">
                            </div>

                            <div class="mb-3">
                                <label class="form-label wiz-label">Rescue Authority *</label>
                                <select
                                    name="RESCUE_AUTHORITY_SELECTION"
                                    class="wiz-control form-select"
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
                                    <label class="form-label wiz-label">Food (days/person)</label>
                                    <input type="text" class="wiz-control form-control" v-model="fp.FLOATPLAN.FOOD_DAYS_PER_PERSON">
                                </div>
                                <div class="col-sm-6">
                                    <label class="form-label wiz-label">Water (days/person)</label>
                                    <input type="text" class="wiz-control form-control" v-model="fp.FLOATPLAN.WATER_DAYS_PER_PERSON">
                                </div>
                            </div>

                            <div class="mb-3">
                                <label class="form-label wiz-label">Notes</label>
                                <textarea rows="2" class="wiz-control form-control" v-model="fp.FLOATPLAN.NOTES"></textarea>
                            </div>

                        </section>

                        <!-- Step 4 -->
                        <section v-if="step === 4" class="wiz-wide">
                            <div class="wiz-wide-head"><h2 class="wiz-title"><span class="visually-hidden">Step 4 – </span>Passengers &amp; Crew</h2></div>
                            <button type="button" class="wiz-btn is-primary visually-hidden-focusable" v-if="step < totalSteps" :disabled="isSaving" @click="nextStep">Continue to step {{ step + 1 }}</button>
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
                        <section v-if="step === 5" class="wiz-wide">
                            <div class="wiz-wide-head"><h2 class="wiz-title"><span class="visually-hidden">Step 5 – </span>Contacts</h2></div>
                            <button type="button" class="wiz-btn is-primary visually-hidden-focusable" v-if="step < totalSteps" :disabled="isSaving" @click="nextStep">Continue to step {{ step + 1 }}</button>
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
                        <section v-if="step === 6" class="wiz-wide">
                            <div class="wiz-wide-head">
                                <div>
                                    <h2 class="wiz-title"><span class="visually-hidden">Step 6 – </span>Trip Itinerary</h2>
                                    <p class="wiz-subtitle">Review the route waypoints and planned stays.</p>
                                </div>
                                <span v-if="showRouteItinerary" class="wiz-leg-count">In Route ({{ itineraryLegs.length }})</span>
                            </div>
                            <button type="button" class="wiz-btn is-primary visually-hidden-focusable" v-if="step < totalSteps" :disabled="isSaving" @click="nextStep">Continue to step {{ step + 1 }}</button>

                            <cfinclude template="../includes/floatplan_itinerary.cfm">
                            <component :is="showRouteItinerary ? 'details' : 'div'" :class="{ 'mt-3': showRouteItinerary }">
                                <summary v-if="showRouteItinerary" class="small">Manage waypoint selections</summary>
                                <h3 v-else class="h6">Waypoints</h3>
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
                            </component>
                        </section>

                        <div v-if="step === 2" hidden>
                            <label class="form-label wiz-label" for="wizardExpectedReturn">Expected Return Date &amp; Time * <span v-if="fp.FLOATPLAN.RETURN_TIMEZONE">({{ fp.FLOATPLAN.RETURN_TIMEZONE }})</span></label>
                            <input
                                type="datetime-local"
                                id="wizardExpectedReturn"
                                name="RETURN_TIME"
                                class="wiz-control form-control"
                                v-model="fp.FLOATPLAN.RETURN_TIME"
                                :class="{ 'is-invalid': hasError('RETURN_TIME') }"
                                :aria-invalid="hasError('RETURN_TIME') ? 'true' : 'false'"
                                @input="handleReturnTimeInput()"
                            />
                            <div class="invalid-feedback" v-if="hasError('RETURN_TIME')">{{ getError('RETURN_TIME') }}</div>
                        </div>

                        <!-- Step 7 -->
                        <section v-if="step === 7" class="wiz-wide">
                            <div class="wiz-wide-head"><h2 class="wiz-title"><span class="visually-hidden">Step 7 – </span>Review</h2></div>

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

                            <button type="button" class="wiz-btn is-primary btn btn-primary w-100" @click="submitPlan" :disabled="isSaving">
                                {{ isSaving ? 'Saving…' : 'Save Float Plan' }}
                            </button>

                            <div class="alert alert-info mt-3 mb-2">
                                <h3 class="h6 mb-2">Premium Save &amp; Send</h3>
                                <p class="small mb-2">Includes the Premium float-plan PDF, email delivery, Active Cruise, premium monitoring, and private Trip/Follow access for this exact float plan.</p>
                                <p class="small mb-3">{{ premiumSendAvailabilityMessage }}</p>
                                <button
                                    v-if="canSendPremiumFloatPlan"
                                    type="button"
                                    class="wiz-btn is-primary btn btn-primary w-100"
                                    @click="submitPlanAndSend"
                                    :disabled="isSaving || checkoutBusy">
                                    {{ isSaving ? 'Sending...' : (hasCommittedPremiumSend ? 'Show Original Premium Send Result' : 'Premium Save &amp; Send') }}
                                </button>
                                <div v-else class="d-grid gap-2">
                                    <button type="button" class="wiz-btn is-primary btn btn-primary" @click="startPremiumCheckout('one_trip')" :disabled="isSaving || checkoutBusy || !oneTripCheckoutAvailable">{{ oneTripCheckoutAvailable ? 'Buy One Trip' : 'Buy One Trip Unavailable' }}</button>
                                    <button type="button" class="wiz-btn btn btn-outline-primary" @click="startPremiumCheckout('monthly')" :disabled="isSaving || checkoutBusy">Monthly Membership</button>
                                    <button type="button" class="wiz-btn btn btn-outline-primary" @click="startPremiumCheckout('yearly')" :disabled="isSaving || checkoutBusy">Annual Membership</button>
                                </div>
                            </div>
                            <a class="wiz-btn btn btn-outline-secondary w-100 mt-2" href="<cfoutput>#request.fpwBase#</cfoutput>/app/dashboard.cfm?openBasicFloatPlan=1">
                                Basic Save &amp; Send
                            </a>
                            <p class="small text-muted mt-2 mb-0">Basic Save &amp; Send remains free and uses the separate Basic Float Plan flow. Your saved Draft is not removed.</p>
                        </section>
                    </div>
                </div>
                </transition>
                <footer class="wiz-footer wizard-nav">
                    <button type="button" class="wiz-btn wiz-footer-start" :disabled="step === 1 || isSaving" @click="prevStep"><svg aria-hidden="true" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><path d="M19 12H5m7 7-7-7 7-7"/></svg>Back</button>
                    <span class="wiz-footer-count">Step {{ step }} of {{ totalSteps }}</span>
                    <button type="button" class="wiz-btn is-primary wiz-footer-end" v-if="step < totalSteps" :disabled="isSaving" @click="nextStep">{{ nextButtonLabel }}<svg aria-hidden="true" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><path d="M5 12h14m-7-7 7 7-7 7"/></svg></button>
                </footer>
            </form>
        </div>
    </div>
</main>

<cfinclude template="../includes/footer_scripts.cfm">

<script src="https://unpkg.com/vue@3/dist/vue.global.prod.js"></script>
<script src="<cfoutput>#request.fpwBase#</cfoutput>/assets/js/app/validate.js"></script>
<script src="<cfoutput>#request.fpwBase#</cfoutput>/assets/js/app/floatplanWizard.js?v=20261207-wiz03"></script>

</body>
</html>
