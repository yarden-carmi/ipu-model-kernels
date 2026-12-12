    SET LR0 CR0 ; SET LR5 CR0 ; SET LR8 CR0 ;;
    SET LR11 CR0 ; SET LR10 {{ cr.s0_m }} ; SET LR14 CR0 ;;
    INC LR11 {{ 62 if in0_d2 == 1 else 126 }} ;;
{% for i in range(5) %}
    {% if i %}INC LR14 1 ;{% endif %} LD.LUT {{ i }} {{ cr.lut_rsqrt }} LR14 ;;
{% endfor %}
row:
    SET LR4 CR0 ; SET LR6 {{ lr.tiles }} ;;
tile:
    SET LR2 LR8 ; SET LR7 {{ lr.chunks }} ;;
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ;;
    MULT.VE LR0 CR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
{% macro fixed_chunk(chunk) %}
    LD.MULT R0 LR2 {{ cr.in0 }} ; SET LR3 CR0 ;;
    DEC LR3 1 ;;
lane_{{ chunk }}:
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR3 1 ; INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; BLT.S LR3 LR11 lane_{{ chunk }} ;;
    INC LR2 1 ;;
{% endmacro %}
{% if s0_k % (64 if in0_d2 == 1 else 128) == 0 and s0_k // (64 if in0_d2 == 1 else 128) <= 32 %}
{% for chunk in range(s0_k // (64 if in0_d2 == 1 else 128)) %}
    {{ fixed_chunk(chunk) }}
{% endfor %}
{% else %}
chunk:
    LD.MULT R0 LR2 {{ cr.in0 }} ; SET LR3 CR0 ;;
    DEC LR3 1 ;;
lane:
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR3 1 ; INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; BLT.S LR3 LR11 lane ;;
    INC LR2 1 ; DEC LR7 1 ;;
    BNE LR7 CR0 chunk ;;
{% endif %}
    LD.MULT R0 LR5 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ;;
    ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.work_qf }}.L {{ cr.tmp }} LR5 ;;
    INC LR5 1 ; DEC LR6 1 ;;
    BNE LR6 CR0 tile ;;
    SET LR8 LR2 ; SUB LR5 LR5 {{ lr.tiles }} ; SET LR6 {{ lr.tiles }} ;;
    SET LR3 CR0 ; MULT.VE LR0 CR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    INC LR3 128 ;;
    LD.MULT.CYCLIC LR5 {{ cr.tmp }} LR3 ;;
    MULT.RC.VS LR3 0 LR0 {{ cr.full }}.L {{ cr.work_qf }}.L ; AGG.SUM.FIRST LR0 {{ cr.full }}.L ; INC LR5 1 ; DEC LR6 1 ;;
    BEQ LR6 CR0 sum_done ;;
sum:
    LD.MULT.CYCLIC LR5 {{ cr.tmp }} LR3 ;;
    MULT.RC.VS LR3 0 LR0 {{ cr.full }}.L {{ cr.work_qf }}.L ; AGG.SUM LR0 {{ cr.full }}.L ; INC LR5 1 ; DEC LR6 1 ;;
    BNE LR6 CR0 sum ;;
sum_done:
    SET LR14 {{ lr.rows }} ;;
    ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.work_qf }}.L {{ cr.tmp }} LR14 ;;
    LD.MULT R0 LR14 {{ cr.tmp }} ; SET LR1 CR0 ;;
    LD.MULT.CYCLIC LR1 {{ cr.norm }} LR0 ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ cr.full }}.L {{ cr.work_qf }}.L ; ACC.ADD.FIRST ; INC LR1 1 ;;
    LD.MULT R0 LR1 {{ cr.norm }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.work_qf }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE rsqrt {{ cr.full }}.L {{ cr.work_qf }}.L {{ cr.tmp }} LR14 ;;
    SUB LR5 LR5 {{ lr.tiles }} ; SET LR6 {{ lr.tiles }} ; SET LR7 CR0 ;;
output:
    LD.MULT.CYCLIC LR14 {{ cr.tmp }} LR3 ;;
    LD.MULT R0 LR5 {{ cr.tmp }} ;;
    MULT.RC.VV LR3 R0 0 LR0 {{ cr.full }}.L {{ cr.work_qf }}.L ; ACC.ADD.FIRST ; INC LR14 1 ;;
    ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_in0 }}.L {{ cr.tmp }} LR14 ;;
    LD.MULT.CYCLIC LR14 {{ cr.tmp }} LR3 ;;
    DEC LR14 1 ;;
    LD.MULT R0 LR7 {{ cr.weight }} ;;
    MULT.RC.VV LR3 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
    INC LR5 1 ; INC LR7 1 ; DEC LR6 1 ;;
    BNE LR6 CR0 output ;;
    DEC LR10 1 ;;
    BNE LR10 CR0 row ;;
    DEC LR5 1 ; DEC {{ lr.rows }} 2 ;;
clear_padding:
    ACTIVATE.QUANTIZE identity {{ cr.full }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; BLT.S LR5 {{ lr.rows }} clear_padding ;;
    HALT ;;
