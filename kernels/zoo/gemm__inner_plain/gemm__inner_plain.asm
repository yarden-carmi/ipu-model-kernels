{# Output-channel tiles, reading each input feature from its native lane. #}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR6 CR0 ;;
    DEC LR5 1 ; SET LR8 LR14 ;;
row:
    SET LR4 CR0 ; SET LR11 {{ cr.tiles }} ;;
    DEC LR4 1 ;;
tile:
    SET LR2 LR6 ; SET LR9 LR15 ;;
    DEC LR2 1 ;;
    MULT.EE LR0 CR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
chunk:
    LD.MULT R0 LR2 {{ cr.in0 }} ; INC LR2 1 ; SET LR7 CR0 ;;
    DEC LR7 1 ;;
    BEQ LR9 CR1 lastchunk ;;
    SET LR10 CR0 ;;
    INC LR10 127 ; B lanes ;;
lastchunk:
    SET LR10 {{ cr.end }} ;;
lanes:
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
    MULT.RC.VE LR0 LR7 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR7 1 ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
    MULT.RC.VE LR0 LR7 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; BLT.S LR7 LR10 lanes ;;
    DEC LR9 1 ; BNE LR9 CR1 chunk ;;
    BEQ LR11 CR1 final_tile ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; DEC LR11 1 ; B tile ;;
final_tile:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ;;
    SET LR6 LR2 ; DEC LR8 1 ; BNE LR8 CR1 row ;;
{# Clear the unused slots of the packed output group. #}
    MULT.EE LR0 CR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    SET LR8 CR0 ;;
{% set padding = out0_d0 * ((out0_d1 + 255) // 256) * ((out0_d2 * 256 + 127) // 128) - out0_d0 * out0_d1 * ((out0_d2 + 127) // 128) %}
{% for i in range(padding // 127) %}    INC LR8 127 ;;
{% endfor %}    INC LR8 {{ padding % 127 }} ; BEQ LR8 CR0 copies ;;
pad:
    ACTIVATE.QUANTIZE identity {{ cr.tail }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; DEC LR8 1 ; BNE LR8 CR1 pad ;;
copies:
{% for h in range(9) %}
    SET LR2 CR0 ; SET LR3 CR0 ; SET LR4 CR0 ;;
    DEC LR3 1 ;;
    INC LR2 {{ h // 3 }} ;;
    DEC LR2 3 ;;
{% for j in range(h) %}    ADD LR3 LR3 {{ cr.seqstride }} ;;
{% endfor %}
{% for j in range((in1_d2 - 1) // 127) %}    INC LR4 127 ;;
{% endfor %}    INC LR4 {{ (in1_d2 - 1) % 127 }} ;;
    LD.MULT R0 LR2 {{ cr.in1 }} ; INC LR2 3 ;;
{% if in1_d2 > 1 %}
copy_{{ h }}:
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR2 {{ cr.in1 }} ; INC LR2 3 ; ACTIVATE.QUANTIZE {{ act_out1 | default('identity') }} {{ cr.full }}.H {{ cr.qf_out1 }}.L {{ cr.out1 }} LR3 ; INC LR3 1 ; DEC LR4 1 ; BNE LR4 CR1 copy_{{ h }} ;;
{% endif %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out1 | default('identity') }} {{ cr.full }}.H {{ cr.qf_out1 }}.L {{ cr.out1 }} LR3 ; INC LR3 1 ;;
    SET LR2 CR0 ; SET LR10 CR0 ;;
{% if h // 3 == 2 %}    INC LR2 1 ;;
{% elif h // 3 == 1 %}    INC LR10 64 ;;
{% endif %}
    LD.MULT.CYCLIC LR2 {{ cr.out0 }} LR0 ;;
    MULT.RC.VE LR10 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_out0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE {{ act_out1 | default('identity') }} {{ cr.full }}.H {{ cr.qf_out1 }}.L {{ cr.out1 }} LR3 ; INC LR3 1 ;;
{% endfor %}
    HALT ;;
