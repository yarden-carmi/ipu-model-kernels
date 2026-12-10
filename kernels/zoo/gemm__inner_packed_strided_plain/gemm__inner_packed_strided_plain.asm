{# Keep the original pipelined weight decomposition, but
   reduce K lanes directly into each output slot instead of vectorizing N. #}
{% set act = act_out0 | default('identity') %}
{% set d = 128 if in0_d3 == 64 and in0_d2 % 2 == 0 else in0_d3 %}
{% set q = k // d %}
{% set r = k % d %}
{% macro seed() %}
    LD.MULT.CYCLIC LR11 {{ cr.w }} LR0 ;;
{% for p in range(2) %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.ds_store }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{{ '.FIRST' if loop.first else '' }} ; INC LR11 1{% if not loop.last %} ; LD.MULT.CYCLIC LR11 {{ cr.w }} LR0{% endif %} ;;
{% endfor %}
{% endmacro %}
{% if out0_d0 == 1 and r == 0 %}
{% macro plane(tag) %}
    SET LR8 LR4 ; SET LR7 CR0 ; LD.MULT R0 LR11 {{ cr.w }} ;;
    ADD LR8 LR8 LR5 ; DEC LR7 1 ; INC LR11 1 ; LD.MULT.CYCLIC LR8 {{ cr.in0 }} LR0 ; BEQ LR14 CR0 {{ tag }}_last ;;
{{ tag }}:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.ds_dot }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR7 {{ cr.ds_dot }}.L ; INC LR7 1 ; ADD LR8 LR8 LR13 ; LD.MULT.CYCLIC LR8 {{ cr.in0 }} LR0 ; BLT.S LR7 LR12 {{ tag }} ;;
{{ tag }}_last:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.ds_dot }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR7 {{ cr.ds_dot }}.L ; INC LR7 1 ; ADD LR8 LR8 LR13 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 {{ cr.out0_d2 }} ; SET LR13 CR0 ; DEC LR1 1 ;;
    INC LR13 {{ q }} ;;
channel:
    SET LR4 CR0 ; SET LR6 {{ cr.out0_d1 }} ;;
group:
    SET LR11 LR2 ; SET LR5 CR0 ; SET LR14 CR0 ;;
    INC LR14 64 ;;
    BLT.S LR14 LR6 full_group ;;
    SET LR14 LR6 ;;
full_group:
    DEC LR14 1 ;;
    SET LR12 LR14 ;;
    DEC LR12 2 ;;
    {{ seed() }}
segment:
{% for p in range(2) %}
    {{ plane('plane' ~ p) }}
{% endfor %}
    INC LR5 1 ;;
    BLT.S LR5 LR13 segment ;;
    SUB LR8 LR8 LR5 ; SET LR7 LR14 ;;
    INC LR8 1 ; INC LR7 1 ;;
    SET LR4 LR8 ; SUB LR6 LR6 LR7 ;;
    BEQ LR6 CR0 last_group ;;
    ACTIVATE.QUANTIZE {{ act }} {{ cr.ds_store }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; B group ;;
last_group:
    INC LR1 1 ; ADD LR2 LR2 {{ cr.channel_stride }} ; DEC LR3 1 ; ACTIVATE.QUANTIZE {{ act }} {{ cr.ds_store }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; BNE LR3 CR1 channel ;;
    HALT ;;
{% else %}
{% macro step(row, phase, quot, rem, tag, immediate=false) %}
    {% if immediate and quot %}INC {{ row }} {{ quot }}{% elif not immediate %}ADD {{ row }} {{ row }} {{ quot }}{% else %}SET {{ row }} {{ row }}{% endif %}{% if rem %} ; INC {{ phase }} {{ rem }}{% endif %} ;;
{% if rem %}
    BLT.S {{ phase }} {{ cr.width }} {{ tag }} ;;
    SUB {{ phase }} {{ phase }} {{ cr.width }} ; INC {{ row }} 1 ;;
{{ tag }}:
{% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR1 1 ; SET LR3 {{ cr.out0_d2 }} ;;
g_channel:
    SET LR4 CR0 ; SET LR5 CR0 ; SET LR6 {{ cr.out0_d1 }} ;;
g_group:
    SET LR7 CR0 ; SET LR11 LR2 ; SET LR8 LR4 ;;
    SET LR9 LR5 ; DEC LR7 1 ;;
{% if out0_d0 > 1 %}
    SET LR15 CR0 ; INC LR15 {{ out0_d0 }} ;;
g_batch_tile:
{% endif %}
    {{ seed() }}
g_slot:
    SET LR10 LR8 ; SET LR11 LR2 ; ADD LR12 {{ cr.k }} LR9 ;;
    INC LR11 2 ; INC LR7 1 ; SET LR13 LR9 ; BEQ LR9 CR0 g_dot ;;
g_phase:
    ADD LR11 LR11 {{ cr.phase_stride }} ; DEC LR13 1 ; BNE LR13 CR1 g_phase ;;
g_dot:
    LD.MULT R0 LR10 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR11 {{ cr.w }} LR0 ; INC LR10 1 ;;
{% for p in range(2) %}
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.ds_dot }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR7 {{ cr.ds_dot }}.L ; INC LR11 1{% if not loop.last %} ; LD.MULT.CYCLIC LR11 {{ cr.w }} LR0{% else %} ; SUB LR12 LR12 {{ cr.width }} ; BLT.S {{ cr.width }} LR12 g_dot{% endif %} ;;
{% endfor %}
{% if out0_d0 == 1 %}
    {{ step('LR4', 'LR5', q, r, 'g_next_m', true) }}
    DEC LR6 1 ; SET LR8 LR4 ; SET LR9 LR5 ; BEQ LR6 CR1 g_last ;;
    SET LR14 CR0 ;;
    INC LR14 63 ;;
    BLT.S LR7 LR14 g_slot ;;
{% else %}
    DEC LR15 1 ; BEQ LR15 CR1 g_next_m ;;
    {{ step('LR8', 'LR9', cr.batch_pitch, (out0_d1 * k) % d, 'g_next_batch') }}
    SET LR14 CR0 ;;
    INC LR14 127 ;;
    BLT.S LR7 LR14 g_slot ;;
    ACTIVATE.QUANTIZE {{ act }} {{ cr.ds_store }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; SET LR11 LR2 ; SET LR7 CR0 ;;
    DEC LR7 1 ; B g_batch_tile ;;
g_next_m:
    {{ step('LR4', 'LR5', q, r, 'g_advance_m', true) }}
    DEC LR6 1 ; BEQ LR6 CR1 g_last ;;
{% endif %}
    ACTIVATE.QUANTIZE {{ act }} {{ cr.ds_store }}.{{ 'L' if out0_d0 == 1 else 'H' }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; B g_group ;;
g_last:
    ACTIVATE.QUANTIZE {{ act }} {{ cr.ds_store }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; ADD LR2 LR2 {{ cr.channel_stride }} ; DEC LR3 1 ; BNE LR3 CR1 g_channel ;;
    HALT ;;
{% endif %}
