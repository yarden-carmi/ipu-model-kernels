{% macro move(coef, step=8) %}
    MULT.RC.VE LR9 {{ coef }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 0 ; ADDBI LRD4 {{ step }} ; ADDBI LRD6 8 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR9 CR0 ;;
    INC LR9 128 ;;
{% if out0_d2 == 1 %}
    SET LR2 CR0 ; LD.MULT R1 LR2 {{ cr.in1 }} ;;
{% endif %}
{% for h in range(out0_d1) %}
    SET LR2 CR0 ; SET LR3 CR0 ;;
    INC LR2 {{ h // 2 }} ;;
    {% for j in range(h) %}ADD LR3 LR3 {{ cr.limit }} ;; INC LR3 1 ;;{% endfor %}
    SET LR10 CR0 ;;
copy_{{h}}:
    LD.MULT R0 LR2 {{ cr.in3 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in3 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    INC LR2 2 ; INC LR3 1 ; INC LR10 1 ;;
    BLT.S LR10 {{ cr.limit }} copy_{{h}} ;;
    SET LR1 CR0 ; SET LR2 CR0 ;;
    INC LR1 {{ (256 + (h // 2) * 64) // 128 }} ; SET LR10 CR0 ; SET LR11 CR0 ;;
    INC LR11 {{ h // 2 }} ;;
    {% if out0_d2 != 1 %}LD.MULT R1 LR2 {{ cr.in1 }} ;;{% endif %}
    {% if out0_d2 != 1 or h % 2 == 0 %}LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR9 ;{% endif %} SET LR4 LR12 ; SET LR5 LR13 ;;
loop_{{h}}:
    MULT.RC.VE LR9 {{ cr.neg }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 0 ; LD.MULT R0 LR11 {{ cr.in2 }} ; SET LR6 LR12 ; SET LR7 LR13 ; ADDBI LRD4 {{ ((h // 2) * 64) % 128 + 32 }} ;;
    {% for i in range(3) %}{{ move(cr.neg) }}{% endfor %}
    {{ move('CR1', -56) }}
    {% for i in range(3) %}{{ move('CR1') }}{% endfor %}
    ACTIVATE.QUANTIZE identity {{ cr.tail }}.L {{ cr.qf_in0 }}.L {{ cr.tmp }} LR0 ;;
    LD.MULT.CYCLIC LR0 {{ cr.tmp }} LR0 ; INC LR2 1 ;;
    MULT.RC.VV LR0 R1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; {% if out0_d2 != 1 %}LD.MULT R1 LR2 {{ cr.in1 }} ;{% endif %} SET LR4 LR12 ; SET LR5 LR13 ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in2 }}.L ; ACC.ADD ; INC LR11 2 ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
{% endfor %}
    HALT ;;
