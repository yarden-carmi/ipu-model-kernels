{% set chunks = (in0_d3 + 127) // 128 %}
{% macro tile(tag, ds) %}
    {# Prescaling distinguishes exact signed zeros from the tiny values
       decoded from an all-zero NX8 row. Isolate signed zeros with gates. #}
    LD.MULT R0 LR5 {{ cr.in1 }} ; ADD LR6 LR2 LR4 ; SET LR8 CR0 ;;
    MULT.VE LR0 {{ cr.prescale }} 0 LR0 {{ ds }} {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_s0 }} {{ ds }} {{ cr.qf_in0 }}.L {{ cr.recip }} LR0 ; INC LR5 1 ; SUB LR7 LR6 LR9 ;;
    LD.MULT R1 LR0 {{ cr.recip }} ; SET LR1 CR1 ;;
    LD.MULT.CYCLIC LR1 {{ cr.recip }} LR12 ; INC LR1 5 ;;
    SET LR1 CR1 ;;
    MULT.VE LR12 {{ cr.gate_gain }} 0 LR0 {{ ds }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.RC.VE LR12 {{ cr.six }} 0 LR0 {{ ds }} {{ cr.qf_in0 }}.L ; ACC.SUB ; ACTIVATE.QUANTIZE relu6 {{ ds }} {{ cr.qf_in0 }}.L {{ cr.recip }} LR1 ;;
    MULT.VE LR12 {{ cr.gate_gain }} 0 LR0 {{ ds }} {{ cr.qf_in0 }}.L ; ACC.SUB.FIRST ;;
    MULT.RC.VE LR12 {{ cr.six }} 0 LR0 {{ ds }} {{ cr.qf_in0 }}.L ; ACC.SUB ; ACTIVATE.QUANTIZE relu6 {{ ds }} {{ cr.qf_in0 }}.L {{ cr.recip }} LR1 ; INC LR1 1 ;;
    LD.MULT.CYCLIC LR1 {{ cr.recip }} LR0 ;;
    LD.MULT R1 LR1 {{ cr.recip }} ; DEC LR1 1 ;;
    MULT.VE LR12 {{ cr.overflow_gain }} 0 LR0 {{ ds }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.RC.VE LR0 {{ cr.overflow_gain }} 0 LR0 {{ ds }} {{ cr.qf_in0 }}.L ; ACC.SUB ; ACTIVATE.QUANTIZE identity {{ ds }} {{ cr.qf_in0 }}.L {{ cr.recip }} LR1 ; INC LR1 2 ;;
    {# Replace exact zeros before forming the finite reciprocal, so they
       cannot set the scale for the other lanes in this broadcast tile. #}
    MULT.VE LR0 {{ cr.prescale }} 0 LR0 {{ ds }} {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ;;
    MULT.VE LR12 {{ cr.fill_gain }} 0 LR0 {{ ds }} {{ cr.qf_in0 }}.L ; ACC.ADD ;;
    MULT.RC.VE LR0 {{ cr.fill_gain }} 0 LR0 {{ ds }} {{ cr.qf_in0 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_s0 }} {{ ds }} {{ cr.qf_in0 }}.L {{ cr.recip }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.recip }} ;;
    MULT.VE LR0 {{ cr.prescale }} 0 LR0 {{ ds }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ ds }} {{ cr.qf_in0 }}.L {{ cr.recip }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.recip }} ;;
    LD.MULT R1 LR1 {{ cr.recip }} ;;
{{ tag }}:
    {# Reuse the finite reciprocal and signed saturation factor across rows.
       The numerator sign gates select a near-limit finite value: an actual
       infinity would be excluded from NX8 row-scale selection. #}
    LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR0 ;;
    MULT.RC.VE LR0 {{ cr.overflow_gain }} 0 LR0 {{ ds }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE relu6 {{ ds }} {{ cr.qf_in0 }}.L {{ cr.recip }} LR1 ; INC LR1 1 ; ADD LR6 LR6 LR9 ;;
    MULT.RC.VE LR0 {{ cr.overflow_gain }} 0 LR0 {{ ds }} {{ cr.qf_in0 }}.L ; ACC.SUB.FIRST ; ACTIVATE.QUANTIZE relu6 {{ ds }} {{ cr.qf_in0 }}.L {{ cr.recip }} LR1 ; INC LR1 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ ds }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR1 {{ cr.recip }} LR12 ; DEC LR1 1 ;;
    MULT.RC.VV LR12 R1 0 LR0 {{ ds }} {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR1 {{ cr.recip }} LR12 ; INC LR1 1 ; ADD LR7 LR7 LR9 ;;
    MULT.RC.VV LR12 R1 0 LR0 {{ ds }} {{ cr.qf_in0 }}.L ; ACC.SUB ; ACTIVATE.QUANTIZE identity {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ; DEC LR1 2 ; INC LR8 1 ; BLT.S LR8 LR13 {{ tag }} ;;
    INC LR4 1 ;;
{% endmacro %}

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR10 CR0 ; DEC LR1 1 ;;
    SET LR12 CR0 ;;
    INC LR12 128 ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ cr.lut_reciprocal }} LR1 ; INC LR1 1 ;;
{% endfor %}
    LD.MULT R0 LR0 {{ cr.in1 }} ; INC LR1 2 ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.masks }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.masks }}.L {{ cr.qf_in1 }}.L ; ACC.SUB ; ACTIVATE.QUANTIZE {{ act_s0 }} {{ cr.masks }}.L {{ cr.qf_in0 }}.L {{ cr.recip }} LR1 ;;
batch:
    SET LR4 CR0 ; SET LR5 LR3 ;;
{% if chunks <= 8 %}
{% for i in range(chunks - 1) %}
    {{ tile('full_' ~ i, cr.masks ~ '.L') }}
{% endfor %}
{% else %}
full_tiles:
    {{ tile('full_rows', cr.masks ~ '.L') }}
    BLT.S LR4 LR15 full_tiles ;;
{% endif %}
    {{ tile('tail_rows', cr.masks ~ '.H') }}
    ADD LR2 LR2 LR11 ; {% if in1_d0 > 1 %}ADD LR3 LR3 LR9 ; {% endif %}INC LR10 1 ; BLT.S LR10 LR14 batch ;;
    HALT ;;
