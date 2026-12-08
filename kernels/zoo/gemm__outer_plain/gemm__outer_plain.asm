    SET LR15 CR0 ; SET LR9 CR0 ; SET LR10 CR0 ;;
    SET LR0 CR0 ; SET LR11 CR0 ;;
    INC LR11 128 ; SET LR12 {{ cr.pixels }} ;;
pixel:
    SET LR14 CR0 ; SET LR13 {{ cr.channels }} ; SET LR7 CR0 ;;
channel:
    LD.MULT.CYCLIC LR14 {{ cr.w }} LR0 ; SET LR5 LR14 ;;
    MULT.RC.VE LR0 CR1 0 LR10 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR7 {{ cr.one }}.L ; INC LR5 1 ;;
    LD.MULT.CYCLIC LR5 {{ cr.w }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR10 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR7 {{ cr.one }}.L ; SET LR4 LR15 ; SET LR8 {{ cr.input_rows }} ; INC LR5 1 ;;
dot:
    LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ;;
    LD.MULT R0 LR5 {{ cr.w }} ;;
{% for i in range(32 if k <= 256 else 8) %}
    MULT.RC.VV LR0 R{{ i % 2 }} 0 LR10 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR7 {{ cr.full }}.L {% if not loop.last %}; LD.MULT R{{ (i + 1) % 2 }} LR5 {{ cr.w }} ; INC LR5 1 {% else %}; INC LR5 1 ; INC LR4 1 ; DEC LR8 1 ; BNE LR8 CR1 dot{% endif %} ;;
{% endfor %}
    INC LR7 1 ; DEC LR13 1 ; ADD LR14 LR14 {{ cr.wstride }} ;;
    BEQ LR13 CR0 last_store ;;
    BNE LR7 LR11 channel ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR9 ; SET LR7 CR0 ;;
    INC LR9 1 ; B channel ;;
last_store:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR9 ; ADD LR15 LR15 {{ cr.input_rows }} ; DEC LR12 1 ;;
    INC LR9 1 ; BNE LR12 CR0 pixel ;;
    HALT ;;
