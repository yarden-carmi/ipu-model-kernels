{% set chunks = (s0_k + in0_d3 - 1) // in0_d3 %}
{% set tiles = (s0_n + 127) // 128 %}
{% set q = cr.scratch_qf ~ '.H' %}
{% set full = cr.full ~ '.L' %}
{% set tail = cr.full ~ '.H' %}
{# Scratch stores retain the high/low residuals used to refine rsqrt and
   multiplication; eliminating them loses the correction terms. #}
{% for i in range(5) %}
{% if i %}INC LR13 1 ;{% endif %} LD.LUT {{ i }} CR0 LR13 ;;
{% endfor %}
    SET LR14 CR0 ; SET LR15 CR0 ; SET LR13 {{ cr.rows }} ;;
row:
    SET LR4 CR0 ; SET LR5 LR14 ; SET LR6 CR0 ;;
tile:
    SET LR7 LR15 ; SET LR0 CR0 ; LD.MULT R0 LR7 {{ cr.in0 }} ;;
    MULT.EE LR0 CR0 0 LR0 {{ full }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
{% for chunk in range(chunks) %}
{% set count = [in0_d3, s0_k - in0_d3 * chunk] | min %}
    SET LR3 CR0 ; SET LR10 CR0 ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ;;
{% if count > 2 %}
    DEC LR3 1 ; INC LR10 {{ count - 3 }} ;;
k_loop_{{ chunk }}:
    MULT.RC.VE LR0 LR3 0 LR0 {{ full }} {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR3 1 ; INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; BLT.S LR3 LR10 k_loop_{{ chunk }} ;;
{% elif count == 2 %}
    MULT.RC.VE LR0 LR3 0 LR0 {{ full }} {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ;;
{% endif %}
    MULT.RC.VE LR0 LR3 0 LR0 {{ full }} {{ cr.qf_in0 }}.L ; ACC.ADD{% if count > 1 %} ; INC LR3 1{% endif %} ; INC LR4 1{% if not loop.last %} ; INC LR7 1 ; LD.MULT R0 LR7 {{ cr.in0 }}{% endif %} ;;
{% endfor %}
    ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.tmp }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ; LD.MULT R0 LR5 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ cr.qf_in1 }}.L ; ACC.ADD ; INC LR6 1 ; INC LR5 1 ;;
    SET LR7 LR6 ;;
    INC LR7 7 ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR7 ;;
    SET LR7 CR0 ;;
    INC LR7 {{ tiles }} ;;
    BLT.S LR6 LR7 tile ;;
    SET LR0 CR0 ; SET LR3 CR0 ; SET LR5 CR0 ;;
    INC LR3 128 ; INC LR5 8 ;;
{% for i in range(tiles) %}
    SET LR7 CR0 ;;
    INC LR7 {{ 8 + i }} ; LD.MULT.CYCLIC LR7 {{ cr.tmp }} LR3 ;;
    MULT.RC.VS LR3 0 LR0 {{ tail if loop.last else full }} {{ q }} ; AGG.SUM{% if loop.first %}.FIRST{% endif %} LR0 {{ tail if loop.last else full }} ;;
{% endfor %}
    ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR0 ; LD.MULT.CYCLIC LR0 {{ cr.scale }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.tmp }} ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ;;
    LD.MULT R0 LR0 {{ cr.epsilon }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD ; SET LR8 CR0 ; ACTIVATE.QUANTIZE rsqrt {{ full }} {{ q }} {{ cr.tmp }} LR0 ;;
    INC LR8 3 ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR8 ;;
    LD.MULT R0 LR8 {{ cr.tmp }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.SUB ; INC LR8 1 ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR8 ;;
    LD.MULT.CYCLIC LR0 {{ cr.tmp }} LR0 ; ADD LR9 LR3 LR3 ;;
    MULT.RC.VS LR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ; INC LR8 1 ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR8 ;;
    LD.MULT.CYCLIC LR8 {{ cr.tmp }} LR3 ;;
    DEC LR8 2 ; LD.MULT R0 LR12 CR0 ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD ;;
    LD.MULT R0 LR8 {{ cr.tmp }} ;;
    MULT.RC.VV LR3 R0 0 LR0 {{ full }} {{ q }} ; ACC.SUB ; INC LR8 1 ; LD.MULT R0 LR8 {{ cr.tmp }} ;;
    MULT.RC.VV LR3 R0 0 LR0 {{ full }} {{ q }} ; ACC.SUB ; INC LR8 1 ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR8 ;;
    LD.MULT.CYCLIC LR8 {{ cr.tmp }} LR3 ;;
    LD.MULT R0 LR12 CR0 ;;
    MULT.RC.VV LR3 R0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR8 ;;
    LD.MULT R0 LR8 {{ cr.tmp }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR8 ;;
    LD.MULT.CYCLIC LR8 {{ cr.tmp }} LR9 ; SET LR5 LR14 ; SET LR7 CR0 ;;
{% for i in range(tiles) %}
    SET LR8 CR0 ; SET LR4 CR0 ;;
    INC LR8 {{ 8 + i }} ; LD.MULT R0 LR8 {{ cr.tmp }} ;;
    MULT.VE LR0 {{ cr.input_scale }} 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ; INC LR4 1 ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR4 ;;
    LD.MULT R0 LR4 {{ cr.tmp }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.SUB ; INC LR4 1 ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR4 ;;
    LD.MULT R0 LR4 {{ cr.tmp }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ;;
    MULT.RC.VV LR9 R0 0 LR0 {{ full }} {{ q }} ; ACC.ADD ; DEC LR4 1 ; LD.MULT R0 LR4 {{ cr.tmp }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ q }} ; ACC.ADD ;;
    MULT.RC.VV LR9 R0 0 LR0 {{ full }} {{ q }} ; ACC.ADD ; ACTIVATE.QUANTIZE identity {{ full }} {{ cr.qf_in0 }}.L {{ cr.tmp }} LR4 ;;
    LD.MULT.CYCLIC LR4 {{ cr.tmp }} LR3 ;;
    ADD LR8 LR7 LR11 ; LD.MULT R0 LR8 CR0 ;;
    MULT.RC.VV LR3 R0 0 LR0 {{ full }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    INC LR8 {{ tiles }} ; LD.MULT R0 LR8 CR0 ;;
    MULT.RC.VV LR3 R0 0 LR0 {{ full }} {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR7 1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ tail if loop.last else full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
    INC LR5 1 ;;
{% endfor %}
    SET LR14 LR5 ; INC LR15 {{ chunks }} ; DEC LR13 1 ; BNE LR13 CR1 row ;;
    HALT ;;
