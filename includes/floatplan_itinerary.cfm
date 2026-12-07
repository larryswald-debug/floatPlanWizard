<p v-if="fp.FLOATPLAN.DEPARTURE_TIMEZONE" class="mb-1"><strong>Trip time zone · {{ fp.FLOATPLAN.DEPARTURE_TIMEZONE }}</strong></p>
<p class="small mb-3">All itinerary times use your departure time zone. UTC times are provided for reference.</p>
<div class="fpw-itinerary" v-if="showRouteItinerary">
    <h3 class="h6 mb-2">In Route ({{ itineraryLegs.length }})</h3>
    <ol class="fpw-itinerary__list">
        <li v-for="entry in itineraryLegs" :key="entry.leg.routeInstanceLegId" class="fpw-itinerary__leg">
            <button type="button" class="fpw-itinerary__summary"
                    :aria-controls="'itinerary-stay-' + entry.leg.legOrder"
                    :aria-expanded="!!expandedItineraryLegs[entry.leg.legOrder]"
                    @click="expandedItineraryLegs[entry.leg.legOrder] = !expandedItineraryLegs[entry.leg.legOrder]">
                <span class="fpw-itinerary__top">
                    <span class="d-flex align-items-center gap-2">
                        <span class="fpw-itinerary__number">Leg {{ entry.leg.legOrder }}</span>
                        <small v-if="entry.note && entry.note.text">Notes</small>
                    </span>
                    <span class="fpw-itinerary__action" :class="{ 'text-danger': entry.stop && entry.stop.error }">
                        <template v-if="entry.stop">{{ entry.stop.error ? 'Check planned departure' : 'Edit stay and notes' }}</template>
                        <template v-else>Final destination · Edit notes</template>
                        <span class="fpw-itinerary__chevron" aria-hidden="true"></span>
                    </span>
                </span>
                <span class="fpw-itinerary__route">{{ entry.leg.startName }} → {{ entry.leg.endName }}</span>
                <span class="fpw-itinerary__times">
                    <span><small>Depart origin</small>{{ entry.originDeparture }}
                        <small v-if="entry.originDepartureUtcLabel">{{ entry.originDepartureUtcLabel }}</small>
                    </span>
                    <span><small>Projected arrival</small>{{ entry.arrival }}
                        <small v-if="entry.arrivalUtcLabel">{{ entry.arrivalUtcLabel }}</small>
                    </span>
                    <template v-if="entry.stop">
                        <span><small>Planned departure from stop</small>{{ entry.plannedDeparture }}
                            <small v-if="entry.plannedDepartureUtcLabel">{{ entry.plannedDepartureUtcLabel }}</small>
                        </span>
                        <span><small>Planned stay</small>{{ entry.stop.error || !scheduleByLeg[entry.leg.legOrder]?.arrival ? '—' : formatStayLength(entry.stop.delayMinutes, true) }}</span>
                    </template>
                </span>
            </button>
            <div v-show="expandedItineraryLegs[entry.leg.legOrder]"
                 :id="'itinerary-stay-' + entry.leg.legOrder" class="fpw-itinerary__editor">
                <fieldset v-if="entry.stop" :disabled="isSaving">
                    <legend class="h6 mb-2">Planned Stay</legend>
                    <div class="row g-2">
                        <label class="col-12 col-sm-6">
                            <span class="form-label small mb-1">Planned Departure Date</span>
                            <input type="date" class="form-control form-control-sm" :value="entry.stop.departureDate"
                                   :disabled="!scheduleByLeg[entry.leg.legOrder]?.arrival" :aria-invalid="!!entry.stop.error"
                                   :aria-describedby="entry.stop.error ? 'stay-error-' + entry.leg.legOrder : null"
                                   @input="editPlannedDeparture(entry.stop, 'departureDate', $event.target.value)">
                        </label>
                        <label class="col-12 col-sm-6">
                            <span class="form-label small mb-1">Planned Departure Time</span>
                            <input type="time" step="60" class="form-control form-control-sm" :value="entry.stop.departureTime"
                                   :disabled="!scheduleByLeg[entry.leg.legOrder]?.arrival" :aria-invalid="!!entry.stop.error"
                                   :aria-describedby="entry.stop.error ? 'stay-error-' + entry.leg.legOrder : null"
                                   @input="editPlannedDeparture(entry.stop, 'departureTime', $event.target.value)">
                        </label>
                    </div>
                    <p v-if="entry.stop.error" :id="'stay-error-' + entry.leg.legOrder" class="small text-danger mt-2 mb-0" role="alert">{{ entry.stop.error }}</p>
                    <p class="small mt-2 mb-0"><strong>Calculated Length of Stay</strong> · {{ entry.stop.error || !scheduleByLeg[entry.leg.legOrder]?.arrival ? '—' : formatStayLength(entry.stop.delayMinutes) }}</p>
                    <p class="small mt-1 mb-0" v-if="!entry.stop.error && entry.stop.hasOvernightWait && scheduleByLeg[entry.stop.nextLegOrder]?.departure">
                        Next departure after overnight wait · {{ scheduleByLeg[entry.stop.nextLegOrder].departure }}
                        <small v-if="entry.overnightDepartureUtcLabel" class="d-block opacity-75">{{ entry.overnightDepartureUtcLabel }}</small>
                    </p>
                </fieldset>
                <div v-if="entry.note" :class="{ 'border-top pt-2 mt-2': entry.stop }">
                    <label :for="'leg-note-' + entry.leg.routeInstanceLegId" class="form-label mb-1">Leg Notes (Optional)</label>
                    <textarea :id="'leg-note-' + entry.leg.routeInstanceLegId" rows="3" class="form-control form-control-sm"
                              placeholder="Reservations, fuel stops, reminders or plans for this leg..."
                              :aria-describedby="'leg-note-count-' + entry.leg.routeInstanceLegId"
                              :disabled="isSaving" :value="entry.note.text"
                              @input="editLegNote(entry.note, $event.target)"></textarea>
                    <small :id="'leg-note-count-' + entry.leg.routeInstanceLegId" class="d-block text-end mt-1">
                        {{ noteLength(entry.note.text) }}/1000
                    </small>
                </div>
            </div>
        </li>
    </ol>
</div>
<div class="mb-3">
    <p v-if="scheduleError" class="small text-danger mb-1" role="alert">{{ scheduleError }}</p>
    <p v-else-if="routeReturnSuggestion.isLoading" class="small mb-1" role="status">Updating route times…</p>
    <p v-else class="d-flex flex-wrap align-items-baseline column-gap-1 mb-1">
        <strong id="wizardArrivalLabel">Estimated Arrival at Final Destination:</strong>
        <span>
            <output class="d-block" aria-labelledby="wizardArrivalLabel">{{ plannedDelayError || !suggestedReturnLabel ? 'Unavailable' : suggestedReturnLabel }}</output>
            <small v-if="suggestedReturnUtcLabel && !plannedDelayError" class="d-block opacity-75">{{ suggestedReturnUtcLabel }}</small>
        </span>
    </p>
</div>
