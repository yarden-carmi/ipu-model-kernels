{% macro ve(x, c, q=cr.qf_in0) %}
    MULT.VE {{ x }} {{ c }} 0 LR0 {{ cr.full }}.L {{ q }}.L
{% endmacro %}
{% macro save(act, slot) %}
    ACTIVATE.QUANTIZE {{ act }} {{ cr.full }}.L {{ cr.qf_in0 }}.L {{ cr.s0 }} {{ slot }}
{% endmacro %}
{% macro vv(index, ra='R0') %}
    MULT.RC.VV {{ index }} {{ ra }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L
{% endmacro %}
{% macro guard(constant, slot) %}
    MULT.EE LR6 {{ constant }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD6 LRD14 7 ; ACTIVATE.QUANTIZE identity {{ cr.full }}.H {{ cr.qf_in0 }}.L {{ cr.s0 }} {{ slot }}
{% endmacro %}
    INC LR3 1 ; INC LR4 2 ; INC LR5 3 ;;
    INC LR6 128 ; INC LR7 4 ; INC LR8 5 ;;
    INC LR12 6 ; ADD LR10 LR6 LR6 ; MULT.EE LR0 CR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ; {{ save('exp2','LR12') }} ;;
spatial:
    {# One denominator vector is shared by all channels in this spatial row. #}
    LD.MULT R0 LR9 {{ cr.in1 }} ; ADD LR11 LR1 LR13 ;;
    {{ ve('LR0', cr.factor, cr.qf_in1) }} ; ACC.ADD.FIRST ; {{ save(act_s0,'LR3') }} ; LD.MULT R1 LR12 {{ cr.s0 }} ;;
    LD.MULT R0 LR3 {{ cr.s0 }} ;;
{% for slot, acc in [('LR4', 'ADD.FIRST'), ('LR5', 'SUB.FIRST')] %}
    {{ ve('LR0','CR1') }} ; ACC.{{ acc }} ;;
    MULT.EE LR6 {{ cr.zero_threshold }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.SUB ; {{ save('relu',slot) }} ;;
{% endfor %}
    LD.MULT R0 LR4 {{ cr.s0 }} ;;
    {{ ve('LR0',cr.correction_scale) }} ; ACC.ADD.FIRST ; LD.MULT R1 LR5 {{ cr.s0 }} ;;
    {{ ve('LR6',cr.correction_scale) }} ; ACC.ADD ; LD.MULT R1 LR12 {{ cr.s0 }} ;;
    {# A guard in the inactive last lane gives an all-zero correction row a nonzero scale. #}
    {{ guard(cr.big, 'LR3') }} ; LD.MULT R1 LR5 {{ cr.s0 }} ;;
    {{ ve('LR0',cr.tiny) }} ; ACC.ADD.FIRST ;;
    {{ ve('LR6',cr.tiny) }} ; ACC.SUB ; LD.MULT R0 LR9 {{ cr.in1 }} ;;
    {{ ve('LR0','CR1',cr.qf_in1) }} ; ACC.ADD ; {{ save(act_s0,'LR0') }} ;;
    LD.MULT.CYCLIC LR0 {{ cr.s0 }} LR0 ;;
    LD.MULT R1 LR3 {{ cr.s0 }} ;;
    MULT.RC.VV LR0 R1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R1 LR12 {{ cr.s0 }} ;;
    {{ guard(cr.big, 'LR3') }} ;;
    LD.MULT.CYCLIC LR3 {{ cr.s0 }} LR6 ;;
    {# Split exceptionally large finite reciprocals before multiplying by the numerator. #}
    LD.MULT R0 LR0 {{ cr.s0 }} ;;
{% for slot, acc in [('LR7', 'ADD.FIRST'), ('LR8', 'SUB.FIRST')] %}
    {{ ve('LR0','CR1') }} ; ACC.{{ acc }} ;;
    MULT.EE LR6 {{ cr.split_limit }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.SUB ; {{ save('relu',slot) }} ;;
{% endfor %}
    LD.MULT R0 LR7 {{ cr.s0 }} ;;
    {{ ve('LR0',cr.tiny) }} ; ACC.ADD.FIRST ; LD.MULT R1 LR8 {{ cr.s0 }} ;;
    {{ ve('LR6',cr.tiny) }} ; ACC.SUB ; LD.MULT R1 LR12 {{ cr.s0 }} ;;
    {{ guard('CR1','LR3') }} ; LD.MULT R1 LR8 {{ cr.s0 }} ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    {{ ve('LR0','CR1') }} ; ACC.SUB ; LD.MULT.CYCLIC LR3 {{ cr.s0 }} LR10 ;;
    {{ ve('LR6','CR1') }} ; ACC.ADD ; {{ save('identity','LR0') }} ;;
    LD.MULT.CYCLIC LR0 {{ cr.s0 }} LR0 ;;
    LD.MULT R1 LR12 {{ cr.s0 }} ;;
    MULT.EE LR6 {{ cr.split_limit }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; {{ save(act_s0,'LR4') }} ;;
    LD.MULT R0 LR1 {{ cr.in0 }} ; DEC LR11 1 ;;
{% macro product() %}
    {{ ve('LR0',cr.big) }} ; ACC.ADD.FIRST ; {{ save('relu6','LR7') }} ;;
    {{ ve('LR0',cr.big) }} ; ACC.SUB.FIRST ; {{ save('relu6','LR8') }} ; LD.MULT R1 LR7 {{ cr.s0 }} ;;
    {{ ve('LR6','CR1') }} ; ACC.SUB.FIRST ; LD.MULT R1 LR8 {{ cr.s0 }} ;;
    {{ ve('LR6','CR1') }} ; ACC.ADD ; {{ save('identity','LR5') }} ; LD.MULT R1 LR7 {{ cr.s0 }} ;;
    {{ ve('LR6',cr.factor) }} ; ACC.ADD.FIRST ; {{ save('relu6','LR7') }} ; LD.MULT R1 LR8 {{ cr.s0 }} ;;
    {{ ve('LR6',cr.factor) }} ; ACC.ADD.FIRST ; {{ save('relu6','LR8') }} ; LD.MULT R1 LR7 {{ cr.s0 }} ;;
    {{ ve('LR6','CR1') }} ; ACC.ADD.FIRST ; LD.MULT R1 LR8 {{ cr.s0 }} ;;
    {{ ve('LR6','CR1') }} ; ACC.SUB ; {{ save('identity','LR8') }} ;;
{% for slot, init, acc in [('LR7','ADD.FIRST','ADD'), ('LR3','SUB.FIRST','SUB')] %}
    {{ vv('LR10') }} ; ACC.{{ init }} ;;
{% for i in range(4) %}
    {{ vv('LR10') }} ; ACC.{{ acc }} ;;
{% endfor %}
    {{ vv('LR10') }} ; ACC.{{ acc }} ; {{ save('relu6',slot) }} ;;
{% endfor %}
    LD.MULT R1 LR3 {{ cr.s0 }} ;;
    {{ ve('LR6','CR1') }} ; ACC.ADD.FIRST ; LD.MULT R1 LR7 {{ cr.s0 }} ;;
    {{ ve('LR6','CR1') }} ; ACC.SUB ; LD.MULT R1 LR4 {{ cr.s0 }} ;;
    {{ guard('CR1','LR3') }} ; LD.MULT R1 LR12 {{ cr.s0 }} ;;
    MULT.EE LR6 CR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R1 LR5 {{ cr.s0 }} ;;
{% for i in range(6) %}
    {{ vv('LR10','R1') }} ; ACC.ADD {% if i == 5 %}; LD.MULT R1 LR4 {{ cr.s0 }}{% endif %} ;;
{% endfor %}
    {{ guard('CR1','LR5') }} ; LD.MULT R1 LR8 {{ cr.s0 }} ;;
    {{ vv('LR0') }} ; ACC.ADD.FIRST ;;
    {{ vv('LR6','R1') }} ; ACC.ADD ; LD.MULT R1 LR5 {{ cr.s0 }} ;;
    {{ ve('LR6','CR1') }} ; ACC.SUB ; LD.MULT R1 LR3 {{ cr.s0 }} ;;
    SET LR2 LR1 ; INC LR1 1 ; {{ ve('LR6',cr.big) }} ; ACC.SUB ; ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2
{% endmacro %}
{% if out0_d1 > 1 %}
channel:
    {{ product() }} ; LD.MULT R0 LR1 {{ cr.in0 }} ; BLT.S LR1 LR11 channel ;;
{% endif %}
    {{ product() }} ;;
    INC LR9 1 ; BLT.S LR9 LR14 spatial ;;
    HALT ;;
