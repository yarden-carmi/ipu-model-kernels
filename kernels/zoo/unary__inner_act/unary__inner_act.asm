{% macro product(ds, control='') %}
    MULT.RC.VV LR0 R0 0 LR0 {{ ds }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4{{ control }} ;;
{% endmacro %}
{% macro divide(tag, half) %}
{% set ds = cr.vector_ds ~ '.' ~ half %}
    LD.MULT R0 LR1 {{ cr.in1 }} ; SET LR5 CR0 ;;
    # Prescale away from the reciprocal's subnormal path, then restore the
    # scale once per denominator row, not once per channel. MULT cannot
    # read the LUT's result directly from the accumulator.
    MULT.VE LR0 {{ cr.scale }} 0 LR0 {{ ds }} {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_s0 }} {{ ds }} {{ cr.qf_in0 }}.L {{ cr.recip }} LR0 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; INC LR1 1 ;;
    LD.MULT R0 LR0 {{ cr.recip }} ; SET LR6 LR2 ;;
    MULT.VE LR0 {{ cr.scale }} 0 LR0 {{ ds }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ ds }} {{ cr.qf_in0 }}.L {{ cr.recip }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.recip }} ; SUB LR4 LR2 {{ cr.plane }} ;;
{% if out0_d1 > 1 %}
channel_{{ tag }}:
    {{ product(ds, ' ; LD.MULT.CYCLIC LR6 ' ~ cr.in0 ~ ' LR0 ; ADD LR4 LR4 ' ~ cr.plane ~ ' ; ADD LR6 LR6 ' ~ cr.plane ~ ' ; INC LR5 1 ; BLT.S LR5 ' ~ cr.channels ~ ' channel_' ~ tag) }}
{% endif %}
    {{ product(ds, ' ; ADD LR4 LR4 ' ~ cr.plane) }}
    INC LR2 1 ;;
{% endmacro %}

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR3 CR0 ;;
    SET LR8 CR0 ; SET LR9 CR0 ;;
    DEC LR3 1 ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ cr.lut_reciprocal }} LR3 ; INC LR3 1 ;;
{% endfor %}
batch:
    SET LR2 LR8 ; SET LR10 CR0 ;;
height:
{% if out0_d3 > 128 %}
    SET LR11 CR0 ;;
chunk:
    {{ divide('full', 'L') }}
    INC LR11 1 ; BLT.S LR11 {{ cr.full_chunks }} chunk ;;
{% endif %}
    {{ divide('tail', 'H') }}
    INC LR10 1 ; BLT.S LR10 LR14 height ;;
    ADD LR8 LR8 {{ cr.batch_rows }} ; INC LR9 1 ; BLT.S LR9 LR15 batch ;;
    HALT ;;
