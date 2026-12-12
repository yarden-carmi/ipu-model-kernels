{# Reuse both reciprocal components across all channels: the zero-denominator
   lanes must not determine the NX8 scale of the ordinary reciprocal lanes. #}
{% macro product(ds, next=false) %}
    MULT.RC.VE LR0 {{ cr.prescale }} 0 LR0 {{ ds }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ ds }} {{ cr.qf_in0 }}.L {{ cr.recip }} LR9 ;;
    LD.MULT.CYCLIC LR9 {{ cr.recip }} LR0 ;;
    MULT.RC.VV LR0 R1 0 LR0 {{ ds }} {{ cr.qf_in0 }}.L ; ACC.SUB.FIRST ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ ds }} {{ cr.qf_in0 }}.L ; ACC.SUB ; LD.MULT R1 LR8 {{ cr.recip }} ;;
    MULT.EE LR11 {{ cr.negative_limit }} 0 LR0 {{ ds }} {{ cr.qf_in0 }}.L ; ACC.MAX ;;
    MULT.EE LR11 {{ cr.baseline }} 0 LR0 {{ ds }} {{ cr.qf_in0 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE identity {{ ds }} {{ cr.qf_out0 }}.L {{ cr.recip }} LR9 ;;
    LD.MULT.CYCLIC LR9 {{ cr.recip }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ ds }} {{ cr.qf_out0 }}.L ; ACC.SUB.FIRST {% if next %}; INC LR1 {{ (in0_d3+3)//4 }} ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 {% endif %};;
    MULT.EE LR11 {{ cr.baseline }} 0 LR0 {{ ds }} {{ cr.qf_in0 }}.L ; ACC.ADD ;;
    MULT.EE LR11 {{ cr.negative_limit }} 0 LR0 {{ ds }} {{ cr.qf_in0 }}.L ; ACC.MAX ; ACTIVATE.QUANTIZE identity {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ; INC LR6 {{ (in0_d3+3)//4 }}{% if next %} ; INC LR2 1 ; LD.MULT R1 LR10 {{ cr.recip }} ; BLT.S LR2 LR12 channel_{{ next }}{% endif %} ;;
{% endmacro %}
{% macro group(tag, ds) %}
    LD.MULT R0 LR3 {{ cr.in1 }} ; ADD LR1 LR4 LR5 ; SET LR2 CR0 ;;
    MULT.VE LR0 {{ cr.gain }} 0 LR0 {{ ds }} {{ cr.qf_in1 }}.L ; ACC.SUB.FIRST ;;
    MULT.VE LR0 {{ cr.gain }} 0 LR0 {{ ds }} {{ cr.qf_in1 }}.L ; ACC.MAX ; ACTIVATE.QUANTIZE relu6 {{ ds }} {{ cr.qf_in0 }}.L {{ cr.recip }} LR10 ;;
    LD.MULT R1 LR10 {{ cr.recip }} ;;
    MULT.VE LR11 CR1 0 LR0 {{ ds }} {{ cr.qf_in0 }}.L ; ACC.SUB.FIRST ; LD.MULT R1 LR8 {{ cr.recip }} ;;
    MULT.EE LR11 CR1 0 LR0 {{ ds }} {{ cr.qf_in0 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE relu {{ ds }} {{ cr.qf_in0 }}.L {{ cr.recip }} LR10 ;;
    LD.MULT R1 LR10 {{ cr.recip }} ;;
    MULT.VE LR0 {{ cr.prescale }} 0 LR0 {{ ds }} {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_s0 }} {{ ds }} {{ cr.qf_in0 }}.L {{ cr.recip }} LR0 ;;
    MULT.VE LR0 {{ cr.prescale }} 0 LR0 {{ ds }} {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR0 {{ cr.recip }} LR0 ;;
    MULT.VE LR11 {{ cr.prescale }} 0 LR0 {{ ds }} {{ cr.qf_in0 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_s0 }} {{ ds }} {{ cr.qf_in0 }}.L {{ cr.recip }} LR10 ;;
    MULT.RC.VV LR0 R1 0 LR0 {{ ds }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ ds }} {{ cr.qf_in0 }}.L {{ cr.recip }} LR0 ; LD.MULT R1 LR10 {{ cr.recip }} ;;
    LD.MULT R0 LR0 {{ cr.recip }} ; SET LR6 LR1 ; INC LR3 1 ;;
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; DEC LR6 {{ (in0_d3+3)//4 }} ;;
{% if in0_d1 > 1 %}
channel_{{ tag }}:
    {{ product(ds, tag) }}
{% endif %}
    {{ product(ds) }}
{% endmacro %}
    SET LR0 CR0 ; SET LR3 CR0 ; SET LR4 CR0 ;;
    SET LR7 CR0 ; SUB LR8 LR0 CR1 ; SET LR9 CR1 ;;
    SET LR10 CR1 ;;
    INC LR10 1 ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ cr.lut_reciprocal }} LR8 ; INC LR8 1 ;;
{% endfor %}
    INC LR8 1 ;;
    LD.MULT R0 LR0 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.store_ds }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.store_ds }}.L {{ cr.qf_in1 }}.L ; ACC.SUB ; DEC LR8 2 ; ACTIVATE.QUANTIZE identity {{ cr.store_ds }}.L {{ cr.qf_in0 }}.L {{ cr.recip }} LR8 ;;
    LD.MULT R1 LR8 {{ cr.recip }} ;;
    MULT.EE LR11 {{ cr.unit_gain }} 0 LR0 {{ cr.store_ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR8 1 ; ACTIVATE.QUANTIZE identity {{ cr.store_ds }}.L {{ cr.qf_in0 }}.L {{ cr.recip }} LR8 ;;
batch:
    SET LR5 CR0 ;;
{% if in0_d3 // 4 <= 8 %}
{% for i in range(in0_d3 // 4) %}
    {{ group('full_' ~ i, cr.store_ds ~ '.L') }}
{% if not loop.last or in0_d3 % 4 %}
    INC LR5 1 ;;
{% endif %}
{% endfor %}
{% else %}
groups:
    {{ group('full', cr.store_ds ~ '.L') }}
    INC LR5 1 ; BLT.S LR5 LR14 groups ;;
{% endif %}
{% if in0_d3 % 4 %}
    {{ group('tail', cr.store_ds ~ '.H') }}
{% endif %}
{% if in0_d0 > 1 %}
    ADD LR4 LR4 LR13 ; INC LR7 1 ; BLT.S LR7 LR15 batch ;;
{% endif %}
    HALT ;;
