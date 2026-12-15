{# Copy each input cache plane to each repeated output head. #}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR7 CR0 ; DEC LR2 1 ;;
{% for h in range(in4_d1) %}
{% for rep in range(out0_d1 // in4_d1) %}
    SET LR3 CR0 ; LD.MULT.CYCLIC LR1 {{ cr.in4 }} LR0 ;;
copy_{{ h }}_{{ rep }}:
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in4 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR1 1 ; INC LR2 1 ; INC LR3 1 ; LD.MULT.CYCLIC LR1 {{ cr.in4 }} LR0 ; BLT.S LR3 LR15 copy_{{ h }}_{{ rep }} ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in4 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR1 1 ; INC LR2 1 ;;
    SET LR8 CR0 ; SET LR9 CR0 ;;
{% if h // 2 %}
    INC LR8 {{ h // 2 }} ;;
{% endif %}
{% if h % 2 %}
    INC LR9 64 ;;
{% endif %}
    LD.MULT.CYCLIC LR8 {{ cr.in0 }} LR0 ;;
    MULT.RC.VE LR9 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.STRIDE 64 on_inv off LR0 ;;
    ACTIVATE.QUANTIZE identity {{ cr.active }}.H {{ cr.qf_in0 }}.L {{ cr.tmp }} LR0 ;;
    LD.MULT.CYCLIC LR0 {{ cr.tmp }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.in1 }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR7 {{ cr.in2 }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in2 }}.L ; ACC.ADD ;;
    ACTIVATE.QUANTIZE identity {{ cr.active }}.H {{ cr.qf_in2 }}.L {{ cr.tmp }} LR0 ;;
    LD.MULT R0 LR7 {{ cr.in3 }} ;;
    LD.MULT R1 LR0 {{ cr.tmp }} ; SET LR4 CR0 ; SET LR5 CR0 ;;
append_{{ h }}_{{ rep }}:
    MULT.EE LR4 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in3 }}.L ; AGG.SUM.FIRST LR5 {{ cr.full }}.H ;;
    INC LR4 128 ; INC LR5 1 ;;
    MULT.EE LR4 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in2 }}.L ; AGG.SUM.FIRST LR5 {{ cr.full }}.H ;;
    DEC LR4 127 ; INC LR5 1 ;;
    BLT.S LR4 LR13 append_{{ h }}_{{ rep }} ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ;;
{% if not loop.last %}
    SUB LR1 LR1 LR14 ;;
{% endif %}
{% endfor %}
    INC LR7 1 ;;
{% endfor %}
    HALT ;;
