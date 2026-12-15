    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    DEC LR1 1 ;;
head:
    SET LR2 CR0 ; SET LR3 CR0 ;;
    DEC LR3 1 ;;
{% if out0_d3 <= 32 %}
    LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR5 ; DEC LR2 1 ;;
{% for j in range(out0_d3) %}
    LD.MULT R0 LR2 {{ cr.in1 }} ; INC LR2 1 ;;
    MULT.RC.VE LR5 LR5 0 LR5 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR3 {{ cr.one }}.L ; INC LR3 1 ; ADD LR0 LR0 {{ cr.step }}{% if not loop.last %} ; LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR5{% endif %} ;;
{% endfor %}
{% else %}
    LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR5 ;;
element:
    LD.MULT R0 LR2 {{ cr.in1 }} ;;
    MULT.RC.VE LR5 LR5 0 LR5 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR3 {{ cr.one }}.L ; ADD LR0 LR0 {{ cr.step }} ; INC LR2 1 ; INC LR3 1 ; LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR5 ; BLT.S LR3 {{ cr.elem_limit }} element ;;
{% endif %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.out_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; INC LR4 1 ; BLT.S LR4 {{ cr.heads_limit }} head ;;
    HALT ;;
