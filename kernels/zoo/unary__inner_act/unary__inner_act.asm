{% set chunks = (out0_d1 + 127) // 128 %}
{% macro product(ds, next=false, control='') %}
    # Keep the two signs separate so a large value cannot erase the other sign before clipping.
    MULT.RC.VE LR0 LR0 0 LR0 {{ ds }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE relu {{ ds }} {{ cr.qf_out0 }}.L {{ cr.clip }} LR0 ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ ds }} {{ cr.qf_in0 }}.L ; ACC.SUB.FIRST ; ACTIVATE.QUANTIZE relu {{ ds }} {{ cr.qf_out0 }}.L {{ cr.clip }} LR9 ; LD.MULT.CYCLIC LR0 {{ cr.clip }} LR6 ;;
    MULT.RC.VE LR6 CR1 0 LR0 {{ ds }} {{ cr.qf_out0 }}.L ; ACC.SUB.FIRST ; LD.MULT.CYCLIC LR9 {{ cr.clip }} LR8 ;;
    MULT.EE LR6 {{ cr.bound }} 0 LR0 {{ ds }} {{ cr.qf_in1 }}.L ; ACC.MAX ; ACTIVATE.QUANTIZE identity {{ ds }} {{ cr.qf_out0 }}.L {{ cr.clip }} LR0 ;;
    MULT.RC.VE LR8 CR1 0 LR0 {{ ds }} {{ cr.qf_out0 }}.L ; ACC.SUB.FIRST ; LD.MULT.CYCLIC LR0 {{ cr.clip }} LR6 ;;
    MULT.EE LR6 {{ cr.bound }} 0 LR0 {{ ds }} {{ cr.qf_in1 }}.L ; ACC.MAX ; ACTIVATE.QUANTIZE identity {{ ds }} {{ cr.qf_out0 }}.L {{ cr.clip }} LR9 ;;
    MULT.RC.VE LR6 {{ cr.up }} 0 LR0 {{ ds }} {{ cr.qf_out0 }}.L ; ACC.SUB.FIRST ; LD.MULT.CYCLIC LR9 {{ cr.clip }} LR8 ;;
    MULT.RC.VE LR8 {{ cr.up }} 0 LR0 {{ ds }} {{ cr.qf_out0 }}.L ; ACC.ADD ; INC LR2 1 ; ACTIVATE.QUANTIZE identity {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2{% if next %} ; INC LR1 1 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0{% endif %}{{ control }} ;;
{% endmacro %}

    LD.MULT R0 LR0 {{ cr.in1 }} ; SET LR9 CR1 ; DEC LR2 1 ;;
{% macro load_lut(base) %}
{% for i in range(5) %}
    INC LR13 1 ; LD.LUT {{ i }} {{ base }} LR13 ;;
{% endfor %}
{% endmacro %}
    {{ load_lut(cr.lut_exp2) }}
    MULT.VE LR0 CR0 0 LR0 {{ cr.one }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE exp2 {{ cr.one }}.L {{ cr.qf_in1 }}.L {{ cr.scalar }} LR0 ; SET LR13 CR0 ;;
    LD.MULT R1 LR0 {{ cr.scalar }} ;;
    {{ load_lut(cr.lut_reciprocal) }}
    MULT.VE LR0 {{ cr.up }} 0 LR0 {{ cr.one }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_s0 }} {{ cr.one }}.L {{ cr.qf_in0 }}.L {{ cr.scalar }} LR0 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.scalar }} ;;
{% if out0_d0 > 1 %}
batch:
    SET LR3 CR0 ;;
{% endif %}
{% if chunks <= 32 %}
{% for i in range(chunks - 1) %}
    {{ product(cr.lanes ~ '.L', true) }}
{% endfor %}
{% else %}
{% if out0_d0 == 1 %}
    SET LR3 CR0 ;;
{% endif %}
chunk:
    {{ product(cr.lanes ~ '.L', true, ' ; INC LR3 1 ; BLT.S LR3 LR7 chunk') }}
{% endif %}
{% if out0_d0 > 1 %}
    {{ product(cr.lanes ~ '.H') }}
    INC LR4 1 ; INC LR1 1 ; BLT.S LR4 LR5 more ;;
    HALT ;;
more:
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; B batch ;;
{% else %}
    {{ product(cr.lanes ~ '.H', false, ' ; HALT') }}
{% endif %}
