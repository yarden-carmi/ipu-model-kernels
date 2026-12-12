    SET LR0 CR0 ; SET LR1 CR0 ; SET LR6 CR0 ;; DEC LR1 1 ;;
channel:
    SET LR5 CR0 ; SET LR2 CR0 ;; DEC LR2 1 ;;
sample:
    SET LR3 LR6 ;; DEC LR3 1 ;;
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; INC LR2 1 ;;
{% for c in range((k + 127) // 128) %}
    LD.MULT R0 LR3 {{ cr.w }} ; INC LR3 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM{% if c == 0 %}.FIRST{% endif %} LR5 {{ cr.full }}.L{% if not loop.last %} ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; INC LR2 1{% endif %} ;;
{% endfor %}
    INC LR5 1 ; BLT.S LR5 {{ cr.block }} sample ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; ADD LR6 LR6 {{ cr.chunks }} ;;
    BLT.S LR1 {{ cr.rows }} channel ;;
    HALT ;;
