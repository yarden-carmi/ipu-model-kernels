{% set stride = out0_d0 * out0_d1 % in0_d2 %}
{% set group = 128 if in0_d2 % 128 == 0 and stride % 128 == 0 else
                64 if in0_d2 % 64 == 0 and stride % 64 == 0 else
                32 if in0_d2 % 32 == 0 and stride % 32 == 0 else
                16 if in0_d2 % 16 == 0 and stride % 16 == 0 else
                 8 if in0_d2 % 8 == 0 and stride % 8 == 0 else 1 %}
{% set phases = in0_d2 // group %}
{% set periodic = in0_d2 <= 256 and phases <= 16 and
    out0_d0 * (phases * 5 + 40) < 500 and
    out0_d0 * ((phases * 3 + 8) * ((out0_d2 + 127) // 128) + 20) < 600 and
    out0_d2 <= 4096 and
    ((out0_d0 * out0_d1 + in0_d2 - 1) // in0_d2) * ((in0_d2 + 127) // 128) < 255 %}
{% macro advance(reg, delta) %}
    {% if delta > 0 %} INC {{ reg }} {{ delta }} ;
    {% elif delta < 0 %} DEC {{ reg }} {{ -delta }} ;
    {% endif %}
{% endmacro %}
{% macro plane(a) %}
    {# in1 packs (d1, d0) into lanes and steps through d2 in memory. #}
    {% set in1_step = (in1_d1 + 128 // in1_d0 - 1) // (128 // in1_d0) %}
    SET LR9 CR0 ; SET LR10 CR0 ; SET LR13 CR0 ;;
    SET LR12 CR0 ; INC LR10 {{ a }} ;;
    INC LR12 {{ a + (128 if periodic else 0) }} ;;
row_{{ a }}:
    SET LR2 CR0 ; SET LR3 LR10 ; SET LR11 LR13 ;;
divide_{{ a }}:
    BLT.S LR3 {{ cr.in0_d2 }} divided_{{ a }} ;;
    SUB LR3 LR3 {{ cr.in0_d2 }} ; INC LR2 {{ (in0_d2 + 127) // 128 }} ; B divide_{{ a }} ;;
divided_{{ a }}:
{% if periodic %}
    // Each phase has a fixed padded-row and lane delta. The lane remainder
    // within a phase is invariant, so dispatch only at the start of a chunk.
    {% for chunk in range((out0_d2 + 127) // 128) %}
    SET LR7 CR0 ; SET LR6 CR0 ;;
    INC LR7 {{ [128, out0_d2 - chunk * 128] | min - 2 }} ;;
    DEC LR6 1 ; SET LR5 CR0 ;;
    INC LR5 {{ group }} ;;
{% for p in range(phases) %}
    {% if not loop.last %}
    BLT.S LR3 LR5 enter_{{ a }}_{{ chunk }}_{{ p }} ; INC LR5 {{ group }} ;;
    {% else %}
    B enter_{{ a }}_{{ chunk }}_{{ p }} ;;
    {% endif %}
{% endfor %}
{% for p in range(phases) %}
    {% set col = p * group %}
    {% set next = (col + stride) % in0_d2 %}
    {% set dr = ((out0_d0 * out0_d1 + col) // in0_d2) * ((in0_d2 + 127) // 128) + next // 128 - col // 128 %}
enter_{{ a }}_{{ chunk }}_{{ p }}:
    {% if col >= 128 %}
    INC LR2 {{ col // 128 }} ; DEC LR3 {{ col // 128 * 128 }} ;;
    {% endif %}
    LD.MULT R0 LR2 {{ cr.in0 }} ; SET LR5 LR3 ;;
phase_{{ a }}_{{ chunk }}_{{ p }}:
    MULT.EE LR5 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR6 {{ cr.one }}.L ; {{ advance('LR2', dr) }} {{ advance('LR3', next % 128 - col % 128) }} LD.MULT R1 LR11 {{ cr.in1 }} ; INC LR6 1 ; BEQ LR6 LR7 exit_{{ a }}_{{ chunk }}_{{ next // 128 }} ;;
    MULT.EE LR12 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; AGG.SUM LR6 {{ cr.one }}.L ; LD.MULT R0 LR2 {{ cr.in0 }} ; SET LR5 LR3 ; INC LR11 {{ in1_step }} ; B phase_{{ a }}_{{ chunk }}_{{ next // group }} ;;
{% endfor %}
{% for page in range((in0_d2 - 1) // 128, -1, -1) %}
exit_{{ a }}_{{ chunk }}_{{ page }}:
    {% if page %}
    DEC LR2 {{ page }} ; INC LR3 {{ page * 128 }} ; B exit_{{ a }}_{{ chunk }}_0 ;;
    {% endif %}
{% endfor %}
    MULT.EE LR12 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; AGG.SUM LR6 {{ cr.one }}.L ; INC LR11 {{ in1_step }} ;;
    {% if not loop.last %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR8 ;;
    INC LR8 1 ;;
    {% endif %}
    {% endfor %}
{% else %}
    {# The load sees LR11 after the increment in the first MULT word. #}
    SET LR7 CR0 ; SET LR6 CR0 ; DEC LR11 {{ in1_step }} ;;
element_{{ a }}:
    SET LR4 LR2 ; SET LR5 LR3 ;;
lane_divide_{{ a }}:
    LD.MULT R0 LR4 {{ cr.in0 }} ; BLT.S LR5 LR14 lane_ready_{{ a }} ;;
    SUB LR5 LR5 LR14 ; INC LR4 1 ; LD.MULT R0 LR4 {{ cr.in0 }} {% if in0_d2 > 256 %}; B lane_divide_{{ a }}{% endif %} ;;
lane_ready_{{ a }}:
    MULT.EE LR5 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR6 {{ cr.one }}.L ; LD.MULT R0 LR11 {{ cr.in1 }} ; ADD LR2 LR2 {{ cr.stride_rows }} ; ADD LR3 LR3 {{ cr.stride_rem }} ; INC LR11 {{ in1_step }} ;;
    MULT.EE LR12 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; AGG.SUM LR6 {{ cr.one }}.L ; INC LR7 1 ; BLT.S LR3 {{ cr.in0_d2 }} no_carry_{{ a }} ;;
    SUB LR3 LR3 {{ cr.in0_d2 }} ; INC LR2 {{ (in0_d2 + 127) // 128 }} ;;
no_carry_{{ a }}:
    INC LR6 1 ; BEQ LR7 {{ cr.out0_d2 }} final_{{ a }} ;;
    BLT.S LR6 LR14 element_{{ a }} ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR8 ;;
    INC LR8 1 ; SET LR6 CR0 ; B element_{{ a }} ;;
{% endif %}
final_{{ a }}:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR8 ;;
    INC LR8 1 ;;
    INC LR10 {{ out0_d0 }} ; INC LR9 1 ; INC LR12 {{ in1_d0 }} ;;
    {% if in1_d1 > 128 // in1_d0 %}
    BLT.S LR12 LR15 packed_ready_{{ a }} ;;
    DEC LR12 {{ (128 // in1_d0) * in1_d0 }} ; INC LR13 1 ;;
packed_ready_{{ a }}:
    {% endif %}
    BLT.S LR9 {{ cr.out0_d1 }} row_{{ a }} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR8 CR0 ; SET LR14 CR0 ;;
    SET LR15 CR0 ; INC LR14 128 ;;
    INC LR15 {{ (128 // in1_d0) * in1_d0 }} ;;
{% if periodic %}
    ADD LR15 LR15 LR14 ;;
{% endif %}
{% for a in range(out0_d0) %}
    {{ plane(a) }}
{% endfor %}
    HALT ;;
