{% macro store(ds, scalar) %}
    MULT.VE LR0 {{ scalar }} 0 LR0 {{ ds }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4
{% endmacro %}
{% macro row(ds, scalar, advance, limit, loop) %}
    LD.MULT R0 LR1 {{ cr.in0 }} ; INC LR4 1 ;;
    {{ store(ds, scalar) }} ; INC LR1 1 ; INC {{ advance }} 1 ; BLT.S {{ advance }} {{ limit }} {{ loop }} ;;
{% endmacro %}
{% macro partial(scalar, suffix) %}
group_{{ suffix }}:
    SET LR3 CR1 ;;
chunk_{{ suffix }}:
    {{ row(cr.ds_pair ~ '.H', scalar, 'LR3', cr.full_chunks, 'chunk_' ~ suffix) }}
    {{ row(cr.ds_pair ~ '.L', scalar, 'LR2', cr.group_end, 'group_' ~ suffix) }}
    HALT ;;
{% endmacro %}
{% macro uniform(scalar) %}
    # Peel the final store so the pipelined loop never reads past the input.
    LD.MULT R0 LR1 {{ cr.in0 }} ; BEQ LR1 {{ cr.loop_end }} {{ caller() | trim }}_last ;;
{{ caller() | trim }}_loop:
    {{ store(cr.ds_pair ~ '.L', scalar) }} ; INC LR4 1 ; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.in0 }} ; BLT.S LR1 {{ cr.loop_end_minus_one }} {{ caller() | trim }}_loop ;;
{{ caller() | trim }}_last:
    {{ store(cr.ds_pair ~ '.L', scalar) }} ; INC LR4 1 ;;
    HALT ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ; BEQ {{ cr.qf_in0 }}.L {{ cr.unsigned_qf }} identity ;;
    SUB LR4 LR0 CR1 ;;
    BEQ {{ cr.qf_in0 }}.L {{ cr.dispatch }}.H e2 ;;
select:
    BEQ {{ cr.last }} {{ cr.dispatch }}.L uniform_scaled ;;
    BEQ {{ cr.full_chunks }} CR0 uniform_scaled ;;
    {{ partial(cr.top, 'scaled') }}
e2:
    BEQ {{ cr.last }} {{ cr.dispatch }}.L attention ;;
    BEQ LR0 CR0 select ;;
uniform_scaled:
    {% call uniform(cr.top) %}scaled{% endcall %}
attention:
    {% call uniform(cr.attention_top) %}attention{% endcall %}
identity:
    SUB LR4 LR0 CR1 ; LD.MULT R0 LR1 {{ cr.in0 }} ; BEQ {{ cr.full_chunks }} CR1 identity_pair ;;
    BEQ {{ cr.full_chunks }} CR0 identity_uniform ;;
    BEQ {{ cr.last }} {{ cr.dispatch }}.L identity_uniform ;;
    {{ partial('CR1', 'identity') }}
identity_uniform:
    {% call uniform('CR1') %}identity{% endcall %}
identity_pair:
    # Alternate full and tail DS, preloading the next row in each store word.
    {{ store(cr.ds_pair ~ '.H', 'CR1') }} ; INC LR4 1 ; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.in0 }} ; BEQ LR1 {{ cr.loop_end_minus_one }} identity_tail ;;
    {{ store(cr.ds_pair ~ '.L', 'CR1') }} ; INC LR4 1 ; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.in0 }} ; BEQ LR0 CR0 identity_pair ;;
identity_tail:
    {{ store(cr.ds_pair ~ '.L', 'CR1') }} ; INC LR4 1 ; HALT ;;
