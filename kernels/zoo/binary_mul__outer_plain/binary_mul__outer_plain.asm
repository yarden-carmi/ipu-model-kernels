    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    LD.MULT R0 LR0 {{ cr.coeff }} ; SET LR3 CR0 ;;
    DEC LR3 1 ; DEC LR1 1 ; DEC LR2 1 ;;
    SET LR5 CR0 ;;
    INC LR5 128 ;;
{% for batch in range(2) %}
{% for channel in range(2) %}
    SET LR4 CR0 ;;
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; INC LR1 1 ;;
{% if in0_d1 > 128 %}
loop_{{ batch }}_{{ channel }}:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.ds_full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; INC LR1 1 ; INC LR3 1 ; INC LR4 1 ; BLT.S LR4 {{ cr.loopend }} loop_{{ batch }}_{{ channel }} ;;
{% endif %}
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.ds_full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ;;
{% endfor %}
    SET LR4 CR0 ;;
    LD.MULT.CYCLIC LR2 {{ cr.in1 }} LR0 ; INC LR2 1 ;;
{% if in0_d1 > 128 %}
copy_{{ batch }}:
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.ds_full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; LD.MULT.CYCLIC LR2 {{ cr.in1 }} LR0 ; INC LR2 1 ; INC LR3 1 ; INC LR4 1 ; BLT.S LR4 {{ cr.loopend }} copy_{{ batch }} ;;
{% endif %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.ds_full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ;;
{% endfor %}
    HALT ;;
