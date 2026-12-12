    SET LR0 CR0 ; SET LR6 CR0 ; SET LR10 CR0 ;;
    INC LR10 {{ out0_d0 }} ;;
    DEC LR6 1 ; SET LR15 CR0 ; SET LR13 CR0 ;;
    INC LR15 128 ;;
batch:
    SET LR1 LR13 ; SET LR9 {{ cr.positions }} ; SET LR11 CR0 ;;
    SET LR12 CR0 ;;
position:
    SET LR5 CR0 ; SET LR14 {{ cr.tiles }} ;;
tile:
    LD.MULT.CYCLIC LR5 {{ cr.w }} LR0 ; SET LR3 LR1 ;;
    SET LR4 LR12 ; SET LR7 {{ cr.lastk }} ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR5 1 ; LD.MULT.CYCLIC LR5 {{ cr.w }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR5 1 ; LD.MULT.CYCLIC LR5 {{ cr.w }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR5 1 ; LD.MULT R0 LR3 {{ cr.in0 }} ;;
    INC LR7 1 ;;
{% set block = 1 %}
{% macro tap(last) %}
    MULT.RC.VE LR0 LR4 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR5 1 ; LD.MULT.CYCLIC LR5 {{ cr.w }} LR0 ;;
    MULT.RC.VE LR0 LR4 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR5 1 ; LD.MULT.CYCLIC LR5 {{ cr.w }} LR0 ;;
    MULT.RC.VE LR0 LR4 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR5 1 ; INC LR3 {{ (in0_d1 // k) * ((in0_d2 + 127) // 128) }}{% if not last %} ; LD.MULT.CYCLIC LR5 {{ cr.w }} LR0{% endif %} ;;
{% endmacro %}
dot:
    LD.MULT.CYCLIC LR5 {{ cr.w }} LR0 ;;
{% for i in range(block) %}
    {{ tap(loop.last) }}
{% endfor %}
    DEC LR7 {{ block }} ;;
    BEQ LR7 CR0 dot_done ;;
    LD.MULT R0 LR3 {{ cr.in0 }} ; B dot ;;
dot_done:
    INC LR6 1 ;;
    DEC LR14 1 ; BEQ LR14 CR1 last_tile ;;
    ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.full }}.H {{ cr.tmp }} LR6 ; B tile ;;
last_tile:
    ACTIVATE.QUANTIZE identity {{ cr.tail }}.L {{ cr.full }}.H {{ cr.tmp }} LR6 ;;
    INC LR11 1 ; INC LR12 1 ; DEC LR9 1 ;;
    BLT.S LR12 LR15 lane_ok ;;
    SUB LR12 LR12 LR15 ; INC LR1 1 ;;
lane_ok:
    BLT.S LR11 {{ cr.lastk }} position ;;
    BEQ LR11 {{ cr.lastk }} position ;;
    SET LR11 CR0 ; SET LR12 CR0{% if k % 128 %} ; INC LR1 1{% endif %} ;;
    BNE LR9 CR0 position ;;
    ADD LR13 LR13 {{ cr.batchstride }} ; DEC LR10 1 ; BNE LR10 CR1 batch ;;
{% if out0_d0 == 2 and out0_d1 % 64 == 0 %}
    SET LR0 CR0 ; SET LR6 CR0 ; SET LR8 {{ cr.ncount }} ;;
    DEC LR6 1 ; SET LR9 CR0 ; SET LR10 CR0 ;;
    SET LR15 CR0 ;; INC LR15 128 ;;
transpose_feature:
    SET LR11 CR0 ; SET LR12 CR0 ;;
    INC LR11 {{ out0_d1 // 64 }} ;;
transpose_group:
    MULT.EE LR0 CR0 0 LR0 {{ cr.full }}.L {{ cr.qf_out0 }}.L ; ACC.ADD.FIRST ; SET LR2 CR0 ; SET LR3 LR12 ;;
    DEC LR2 1 ; ADD LR3 LR3 LR10 ; SET LR5 CR0 ;;
    ADD LR4 LR3 {{ cr.scratchbatch }} ; INC LR5 64 ;;
transpose_position:
    LD.MULT R0 LR3 {{ cr.tmp }} ;;
    MULT.EE LR9 CR1 0 LR0 {{ cr.full }}.L {{ cr.full }}.H ; AGG.SUM LR2 {{ cr.tail }}.H ; INC LR2 1 ; LD.MULT R0 LR4 {{ cr.tmp }} ;;
    MULT.EE LR9 CR1 0 LR0 {{ cr.full }}.L {{ cr.full }}.H ; AGG.SUM LR2 {{ cr.tail }}.H ; INC LR2 1 ; ADD LR3 LR3 {{ cr.tiles }} ; ADD LR4 LR4 {{ cr.tiles }} ;;
    DEC LR5 1 ; BNE LR5 CR1 transpose_position ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ; INC LR6 1 ;;
    INC LR12 {{ 64 * ((n + 127) // 128) }} ; DEC LR11 1 ; BNE LR11 CR1 transpose_group ;;
    INC LR9 1 ; DEC LR8 1 ; BEQ LR8 CR1 transpose_done ;;
    BLT.S LR9 LR15 transpose_feature ;;
    SET LR9 CR0 ; INC LR10 1 ; B transpose_feature ;;
transpose_done:
{% endif %}
    HALT ;;
