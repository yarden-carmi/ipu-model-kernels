    SET LR8 CR0 ; SET LR0 CR0 ;;
    INC LR8 128 ; LD.MULT.CYCLIC LR0 {{ cr.in1 }} LR8 ;;
{% for h in range(4) %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    INC LR1 {{ h // 2 }} ; INC LR2 {{ h }} ;;
    {% if h % 2 == 0 %}LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;{% endif %}
    SET LR4 {{ cr.idxlo }} ; SET LR5 {{ cr.idxhi }} ; SET LR6 {{ cr.idxlo }} ;;
    SET LR7 {{ cr.idxhi }} ; SET LR3 CR0 ;;
    INC LR3 {{ (h % 2) * 64 + 32 }} ;;
    {% for j in range(4) %}
    MULT.RC.VE LR3 {{ cr.neg }} 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 0{% if j %} ; ADDBI LRD4 8 ; ADDBI LRD6 8{% endif %} ;;
    {% endfor %}
    SET LR4 {{ cr.idxlo }} ; SET LR5 {{ cr.idxhi }} ; SET LR6 {{ cr.idxlo }} ;;
    SET LR7 {{ cr.idxhi }} ; SET LR3 CR0 ;;
    ADDBI LRD6 32 ; INC LR3 {{ (h % 2) * 64 }} ;;
    {% for j in range(4) %}
    MULT.RC.VE LR3 CR1 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 0{% if j %} ; ADDBI LRD4 8 ; ADDBI LRD6 8{% endif %} ;;
    {% endfor %}
    ACTIVATE.QUANTIZE identity {{ cr.ds }}.H {{ cr.qf_in0 }}.L {{ cr.tmp }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.tmp }} ;;
    MULT.RC.VV LR8 R0 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE identity {{ cr.ds }}.H {{ cr.qf_in0 }}.L {{ cr.tmp }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.tmp }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR2 {{ cr.in2 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.ds }}.L {{ cr.qf_in2 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
{% endfor %}
    HALT ;;
