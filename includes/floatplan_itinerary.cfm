<div class="wiz-info">
    <svg aria-hidden="true" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><circle cx="12" cy="12" r="9"/><path d="M12 11v5M12 7.5h.01"/></svg>
    <span><template v-if="fp.FLOATPLAN.DEPARTURE_TIMEZONE">Trip Time Zone: {{ fp.FLOATPLAN.DEPARTURE_TIMEZONE }}. </template>All itinerary times use your departure time zone. UTC times are provided for reference.</span>
</div>
<ol class="fpw-itinerary fpw-itinerary__list wiz-itinerary" v-if="showRouteItinerary">
    <li v-for="entry in itineraryLegs" :key="entry.leg.routeInstanceLegId" class="fpw-itinerary__leg wiz-leg">
        <button type="button" class="fpw-itinerary__summary wiz-leg-head"
                :aria-controls="'itinerary-stay-' + entry.leg.legOrder"
                :aria-expanded="!!expandedItineraryLegs[entry.leg.legOrder]"
                @click="expandedItineraryLegs[entry.leg.legOrder] = !expandedItineraryLegs[entry.leg.legOrder]">
            <span class="wiz-leg-meta">
                <span class="wiz-leg-index text-uppercase">Leg {{ entry.leg.legOrder }}</span>
                <span class="wiz-leg-meta-right" :class="{ 'text-danger': entry.stop && entry.stop.error }">
                    <template v-if="entry.note && entry.note.text">
                        <svg aria-hidden="true" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><path d="M13 21H5a2 2 0 0 1-2-2V5a2 2 0 0 1 2-2h14a2 2 0 0 1 2 2v8zM13 21v-6a2 2 0 0 1 2-2h6"/></svg>
                        <span>Notes ·</span>
                    </template>
                    <span v-if="entry.stop">{{ entry.stop.error ? 'Check planned departure' : 'Edit stay and notes' }}</span>
                    <span v-else>Final destination · Edit notes</span>
                    <svg aria-hidden="true" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><path :d="expandedItineraryLegs[entry.leg.legOrder] ? 'm6 15 6-6 6 6' : 'm6 9 6 6 6-6'"/></svg>
                </span>
            </span>
            <span class="fpw-itinerary__route wiz-leg-name">{{ entry.leg.startName }} → {{ entry.leg.endName }}</span>
            <span class="fpw-itinerary__times wiz-times" :class="{ 'is-final': !entry.stop }">
                <span>
                    <span class="wiz-time-label">Depart origin</span>
                    <span class="wiz-time-value">{{ entry.originDeparture }}</span>
                    <span v-if="entry.originDepartureUtcLabel" class="wiz-utc">{{ entry.originDepartureUtcLabel }}</span>
                </span>
                <span>
                    <span class="wiz-time-label">Projected arrival</span>
                    <span class="wiz-time-value">{{ entry.arrival }}</span>
                    <span v-if="entry.arrivalUtcLabel" class="wiz-utc">{{ entry.arrivalUtcLabel }}</span>
                </span>
                <template v-if="entry.stop">
                    <span>
                        <span class="wiz-time-label">Planned departure from stop</span>
                        <span class="wiz-time-value">{{ entry.plannedDeparture }}</span>
                        <span v-if="entry.plannedDepartureUtcLabel" class="wiz-utc">{{ entry.plannedDepartureUtcLabel }}</span>
                    </span>
                    <span>
                        <span class="wiz-time-label">Planned stay</span>
                        <span class="wiz-time-value wiz-stay">{{ entry.stop.error || !scheduleByLeg[entry.leg.legOrder]?.arrival ? '—' : formatStayLength(entry.stop.delayMinutes, true) }}</span>
                    </span>
                </template>
            </span>
        </button>
        <div v-show="expandedItineraryLegs[entry.leg.legOrder]"
             :id="'itinerary-stay-' + entry.leg.legOrder" class="fpw-itinerary__editor wiz-leg-expanded">
            <div class="wiz-form-grid">
                <fieldset v-if="entry.stop" :disabled="isSaving" class="wiz-span-all">
                    <legend class="wiz-section-title float-none">Planned Stay</legend>
                    <div class="wiz-form-grid">
                        <label>
                            <span class="wiz-label">Planned Departure Date</span>
                            <span class="wiz-field-icon">
                                <input type="date" class="form-control wiz-control" :value="entry.stop.departureDate"
                                       :disabled="!scheduleByLeg[entry.leg.legOrder]?.arrival" :aria-invalid="!!entry.stop.error"
                                       :aria-describedby="entry.stop.error ? 'stay-error-' + entry.leg.legOrder : null"
                                       @input="editPlannedDeparture(entry.stop, 'departureDate', $event.target.value)">
                                <svg aria-hidden="true" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><rect x="3" y="5" width="18" height="16" rx="2"/><path d="M16 3v4M8 3v4M3 10h18"/></svg>
                            </span>
                        </label>
                        <label>
                            <span class="wiz-label">Planned Departure Time</span>
                            <span class="wiz-field-icon">
                                <input type="time" step="60" class="form-control wiz-control" :value="entry.stop.departureTime"
                                       :disabled="!scheduleByLeg[entry.leg.legOrder]?.arrival" :aria-invalid="!!entry.stop.error"
                                       :aria-describedby="entry.stop.error ? 'stay-error-' + entry.leg.legOrder : null"
                                       @input="editPlannedDeparture(entry.stop, 'departureTime', $event.target.value)">
                                <svg aria-hidden="true" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><circle cx="12" cy="12" r="9"/><path d="M12 7v5l3 2"/></svg>
                            </span>
                        </label>
                        <p v-if="entry.stop.error" :id="'stay-error-' + entry.leg.legOrder" class="wiz-span-all small text-danger m-0" role="alert">{{ entry.stop.error }}</p>
                        <p class="wiz-span-all wiz-time-value wiz-stay m-0">Calculated Length of Stay: {{ entry.stop.error || !scheduleByLeg[entry.leg.legOrder]?.arrival ? '—' : formatStayLength(entry.stop.delayMinutes) }}</p>
                        <p class="wiz-span-all small m-0" v-if="!entry.stop.error && entry.stop.hasOvernightWait && scheduleByLeg[entry.stop.nextLegOrder]?.departure">
                            Next departure after overnight wait · {{ scheduleByLeg[entry.stop.nextLegOrder].departure }}
                            <small v-if="entry.overnightDepartureUtcLabel" class="wiz-utc">{{ entry.overnightDepartureUtcLabel }}</small>
                        </p>
                    </div>
                </fieldset>
                <div v-if="entry.note" class="wiz-span-all">
                    <label :for="'leg-note-' + entry.leg.routeInstanceLegId" class="wiz-label">Leg Notes (Optional)</label>
                    <textarea :id="'leg-note-' + entry.leg.routeInstanceLegId" rows="3" class="form-control wiz-control wiz-note"
                              placeholder="Reservations, fuel stops, reminders or plans for this leg..."
                              :aria-describedby="'leg-note-count-' + entry.leg.routeInstanceLegId"
                              :disabled="isSaving" :value="entry.note.text"
                              @input="editLegNote(entry.note, $event.target)"></textarea>
                    <p :id="'leg-note-count-' + entry.leg.routeInstanceLegId" class="wiz-note-meta">
                        {{ noteLength(entry.note.text) }}/1000
                    </p>
                </div>
            </div>
        </div>
    </li>
</ol>
<p v-if="scheduleError" class="wiz-return small text-danger mb-0" role="alert">{{ scheduleError }}</p>
<p v-else-if="routeReturnSuggestion.isLoading" class="wiz-return small mb-0" role="status">Updating route times…</p>
<div v-else class="wiz-return">
    <span id="wizardArrivalLabel" class="wiz-time-label">Estimated Arrival at Final Destination:</span>
    <output class="wiz-time-value" aria-labelledby="wizardArrivalLabel">{{ plannedDelayError || !suggestedReturnLabel ? 'Unavailable' : suggestedReturnLabel }}</output>
    <small v-if="suggestedReturnUtcLabel && !plannedDelayError" class="wiz-utc">{{ suggestedReturnUtcLabel }}</small>
</div>
