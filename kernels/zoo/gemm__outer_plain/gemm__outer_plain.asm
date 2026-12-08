    SET LR0 CR0 ; SET LR2 CR0 ; SET LR8 CR0 ;;
    SET LR13 {{ cr.batches }} ; DEC LR8 1 ;;
batch:
    SET LR10 {{ cr.pixels }} ;;
row:
    SET LR12 LR15 ;;
group:
    SET LR14 CR0 ; SET LR11 CR0 ;;
pixel:
    SET LR3 {{ cr.channels }} ; SET LR5 CR0 ;;
    DEC LR5 1 ;;
{% if k <= 128 %}
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
{% endif %}
channel:
{% if k <= 128 %}
    LD.MULT R0 LR5 {{ cr.w }} ; INC LR5 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR11 {{ cr.full }}.L ; LD.MULT R0 LR5 {{ cr.w }} ; INC LR5 1 ;;
{% else %}
    SET LR4 LR2 ; SET LR7 {{ cr.chunks }} ;;
    DEC LR4 1 ;;
    LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ; INC LR4 1 ;;
    LD.MULT R0 LR5 {{ cr.w }} ; INC LR5 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR11 {{ cr.full }}.L ; DEC LR7 1 ;;
    BEQ LR7 CR0 bias_add ;;
chunk:
    LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ; INC LR4 1 ;;
    LD.MULT R0 LR5 {{ cr.w }} ; INC LR5 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR11 {{ cr.full }}.L ; DEC LR7 1 ; BNE LR7 CR1 chunk ;;
bias_add:
    LD.MULT R0 LR5 {{ cr.w }} ; INC LR5 1 ;;
{% endif %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR11 {{ cr.full }}.L ; DEC LR3 1 ;;
    INC LR11 1 ;;
    BNE LR11 {{ cr.lanes }} not_full ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR8 ; INC LR8 1 ; SET LR11 CR0 ;;
not_full:
    BNE LR3 CR0 channel ;;
    ADD LR2 LR2 {{ cr.chunks }} ; DEC LR10 1 ; DEC LR12 1 ;;
    INC LR14 1 ;;
    BEQ LR12 CR0 end_group ;;
    BEQ LR14 CR1 pixel ;;
end_group:
{% if n % 128 == 0 %}
    BEQ LR14 CR1 odd_padding ;;
{% endif %}
    BEQ LR11 CR0 group_stored ;;
    BEQ LR14 CR1 odd_store ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR8 ; INC LR8 1 ;;
    B group_stored ;;
odd_store:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.odd_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR8 ; INC LR8 1 ;;
{% if (2*n+127)//128 > (n+127)//128 %}
odd_padding:
    SET LR7 CR0 ;;
    INC LR7 {{ (2*n+127)//128 - (n+127)//128 }} ;;
odd_pad:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.empty }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR8 ; INC LR8 1 ; DEC LR7 1 ; BNE LR7 CR1 odd_pad ;;
{% endif %}
group_stored:
    BNE LR12 CR0 group ;;
    BNE LR10 CR0 row ;;
    DEC LR13 1 ; BNE LR13 CR1 batch ;;
    HALT ;;
