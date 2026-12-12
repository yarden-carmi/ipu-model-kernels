{% macro move(coef, step=8) %}
    MULT.RC.VE LR9 {{ coef }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 0 ; ADDBI LRD4 {{ step }} ; ADDBI LRD6 8 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR9 CR0 ;;
    INC LR9 128 ;;
{% for h in range(out0_d1) %}
    {% set head = h // (out0_d1 // in2_d1) %}
    SET LR1 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
    INC LR1 {{ ((256 if in2_d1 == 2 else 0) + head * 64) // 128 }} ; SET LR10 CR0 ;;
    {% for j in range(h) %}ADD LR3 LR3 {{ cr.limit }} ;; INC LR3 1 ;;{% endfor %}
    SET LR11 CR0 ;;
    INC LR11 {{ head }} ;;
    DEC LR3 1 ;;
    LD.MULT R1 LR2 {{ cr.in1 }} ;;
loop_{{h}}:
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR9 ; SET LR4 LR12 ; SET LR5 LR13 ; INC LR3 1 ;;
    MULT.RC.VE LR9 {{ cr.neg }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 0 ; SET LR6 LR12 ; SET LR7 LR13 ; ADDBI LRD4 {{ (head * 64) % 128 + 32 }} ;;
    {% for i in range(3) %}{{ move(cr.neg) }}{% endfor %}
    {{ move('CR1', -56) }}
    {% for i in range(3) %}{{ move('CR1') }}{% endfor %}
    ACTIVATE.QUANTIZE identity {{ cr.tail }}.L {{ cr.qf_in0 }}.L {{ cr.tmp }} LR0 ;;
    LD.MULT.CYCLIC LR0 {{ cr.tmp }} LR0 ;;
    MULT.RC.VV LR0 R1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR11 {{ cr.in2 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in2 }}.L ; ACC.ADD ; INC LR11 {{ in2_d1 }} ; INC LR2 1 ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; LD.MULT R1 LR2 {{ cr.in1 }} ; ADD LR1 LR1 {{ cr.step }} ; INC LR10 1 ; BLT.S LR10 {{ cr.limit }} loop_{{h}} ;;
{% endfor %}
    HALT ;;
