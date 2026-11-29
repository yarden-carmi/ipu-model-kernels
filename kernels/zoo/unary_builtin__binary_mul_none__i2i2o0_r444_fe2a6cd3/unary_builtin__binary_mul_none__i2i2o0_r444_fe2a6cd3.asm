{% set ds = cr.full ~ '.H' %}
{% macro st(act, lr, shape=ds) %}; ACTIVATE.QUANTIZE {{ act }} {{ shape }} {{ cr.qf_in0 }}.L {{ cr.s0 }} {{ lr }}{% endmacro %}
{% macro ar(s, a, qf=cr.qf_in0) %}MULT.VE LR0 {{ s }} 0 LR0 {{ ds }} {{ qf }}.L ; ACC.{{ a }}{% endmacro %}
{% macro prepare() %}
    {# Detect signed zero denominators before preparing the finite weights. #}
    ADD LR7 LR9 CR1 ; LD.MULT R0 LR1 {{ cr.in1 }} ;;
    LD.MULT R1 LR7 {{ cr.s0 }} ;;
    ADD LR7 LR1 LR12 ; {{ ar(cr.factor,'ADD.FIRST',cr.qf_in1) }} ;;
    MULT.EE LR10 {{ cr.anchor }} 0 LR0 {{ ds }} {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD0 LRD10 7 {{ st(act_s0,'LR7',cr.full~'.L') }} ;;
    LD.MULT R0 LR7 {{ cr.s0 }} ;;
{% for acc, slot in [('ADD.FIRST','LR8'),('SUB.FIRST','LR9')] %}
    {{ ar('CR1',acc) }} ;;
    MULT.EE LR10 {{ cr.zero_threshold }} 0 LR0 {{ ds }} {{ cr.qf_in0 }}.L ; ACC.SUB ;;
    MULT.EE LR10 CR1 0 LR0 {{ ds }} {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD0 LRD10 7 {{ st('relu6',slot,cr.full~'.L') }} ;;
{% endfor %}
    LD.MULT R0 LR8 {{ cr.s0 }} ;;
    {{ ar(cr.restore,'ADD.FIRST') }} ; LD.MULT R0 LR9 {{ cr.s0 }} ;;
    {{ ar(cr.restore,'SUB') }} {{ st('identity','LR7') }} ;;
    LD.MULT R0 LR1 {{ cr.in1 }} ; SET LR10 CR0 ; SET LR7 CR0 ;;
    INC LR7 {{ out0_d2 - 1 }} ;;
scalar_prep:
    {# Double before reciprocal so a decoded 2^-127 does not take the subnormal path. #}
    MULT.EE LR10 CR1 0 LR0 {{ ds }} {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ;;
    MULT.EE LR10 CR1 0 LR0 {{ ds }} {{ cr.qf_in1 }}.L ; ACC.ADD {{ st(act_s0,'LR3') }} ;;
    LD.MULT R0 LR3 {{ cr.s0 }} ;;
    {{ ar('CR1','ADD.FIRST') }} ;;
    {{ ar('CR1','ADD') }} {{ st('identity','LR3') }} ; LD.MULT R0 LR1 {{ cr.in1 }} ;;
    INC LR3 1 ; INC LR10 1 ; BLT.S LR10 LR7 scalar_prep ;;
    SET LR10 CR0 ; SET LR11 {{ lr.lane }} ;;
    INC LR1 1 ; INC LR10 128 ;;
{% endmacro %}

{% macro output() %}
    ADD LR7 LR1 LR12 ; LD.MULT R0 LR14 {{ cr.in0 }} ;;
{% for a, slot in [('ADD','LR8'),('SUB','LR9')] %}
    {{ ar(cr.sign_scale,a~'.FIRST') }} {% if loop.first %}; LD.MULT.CYCLIC LR7 {{ cr.s0 }} LR10 {% endif %};;
{% for j in range(4) %}
    {{ ar(cr.sign_scale,a) }} ;;
{% endfor %}
    {{ ar(cr.sign_scale,a) }} {{ st('relu6',slot) }} ;;
{% endfor %}
    LD.MULT R0 LR8 {{ cr.s0 }} ;;
    {{ ar('CR1','ADD.FIRST') }} ; LD.MULT R0 LR9 {{ cr.s0 }} ;;
    {{ ar('CR1','SUB') }} {{ st('identity','LR8') }} ; LD.MULT.CYCLIC LR14 {{ cr.in0 }} LR0 ;;
    LD.MULT R1 LR8 {{ cr.s0 }} ; SET LR11 LR10 ; SET LR10 CR0 ; SET LR7 CR0 ;;
    LD.MULT R0 LR3 {{ cr.s0 }} ; INC LR7 {{ [out0_d2 - 2, 0] | max }} ; DEC LR11 1 ;;
    {% macro elem(prefetch) %}
    MULT.RC.VE LR10 LR0 0 LR0 {{ cr.single }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST {% if prefetch %}; LD.MULT R0 LR3 {{ cr.s0 }}{% endif %} ; INC LR3 1 ; INC LR11 1 ;;
    MULT.RC.VE LR11 LR11 0 LR0 {{ cr.single }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE identity {{ cr.single }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; INC LR10 1 {% if prefetch %}; BLT.S LR10 LR7 elements{% endif %} ;;
    {% endmacro %}
    {% if out0_d2 > 1 %}
elements:
    {{ elem(true) }}
    {% endif %}
    {{ elem(false) }}
    SET LR10 CR0 ; INC LR1 1 ; INC LR14 1 ;;
    INC LR10 128 ;;
{% endmacro %}

    ADD LR8 LR12 LR12 ; INC LR10 128 ;;
    ADD LR9 LR8 CR1 ; MULT.VE LR0 CR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    ADD LR3 LR9 CR1 {{ st('exp2','LR3',cr.full~'.L') }} ;;
    INC LR3 1 ; DEC LR2 1 ;;
    SET LR4 LR3 ; SET LR5 LR13 ;;
prep:
    {{ prepare() }}
    BLT.S LR1 LR5 prep ;;
    SET LR6 LR15 ;;
channel:
    SET LR1 CR0 ; SET LR3 LR4 ;;
row:
    {{ output() }}
    BLT.S LR1 LR5 row ;;
    DEC LR6 1 ; BLT.S CR1 LR6 channel ;;
    HALT ;;
