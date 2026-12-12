{# First draft: fused GEMM and residual, awaiting normalization. #}
{% set tiles = (s0_n + 127) // 128 %}
{% set full = cr.full ~ '.L' %}
{% for i in range(5) %}
{% if i %}INC LR13 1 ;{% endif %} LD.LUT {{ i }} CR0 LR13 ;;
{% endfor %}
    SET LR0 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    SET LR1 CR0 ;;
    INC LR1 1 ;;
    SET LR6 CR0 ;;
tile:
    SET LR7 CR0 ; SET LR8 CR0 ; LD.MULT R0 LR7 {{ cr.in0 }} ;;
    MULT.EE LR0 CR0 0 LR0 {{ full }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
{% for chunk in range((s0_k + 63) // 64) %}
    LD.MULT R0 LR7 {{ cr.in0 }} ; SET LR3 CR0 ; SET LR10 CR0 ;;
    DEC LR3 1 ; INC LR10 {{ [64, s0_k - chunk * 64] | min - 3 }} ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ;;
k_loop_{{ chunk }}:
    MULT.RC.VE LR0 LR3 0 LR0 {{ full }} {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR3 1 ; INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; BLT.S LR3 LR10 k_loop_{{ chunk }} ;;
    MULT.RC.VE LR0 LR3 0 LR0 {{ full }} {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR3 1 ; INC LR4 1 ; INC LR7 1 ;;
{% endfor %}
    LD.MULT R0 LR5 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ cr.qf_in1 }}.L ; ACC.ADD ;;
    SET LR8 LR6 ;;
    INC LR8 8 ;;
    ACTIVATE.QUANTIZE identity {{ full }} {{ cr.scratch_qf }}.H {{ cr.tmp }} LR8 ; INC LR5 1 ; INC LR6 1 ;;
    SET LR10 CR0 ;;
    INC LR10 {{ tiles }} ;;
    BLT.S LR6 LR10 tile ;;
    SET LR0 CR0 ; SET LR3 CR0 ; SET LR5 CR0 ;;
    INC LR3 128 ; INC LR5 8 ;;
{% for i in range(tiles) %}
    SET LR7 CR0 ;;
    INC LR7 {{ 8 + i }} ; LD.MULT.CYCLIC LR7 {{ cr.tmp }} LR3 ;;
    MULT.RC.VS LR3 0 LR0 {{ cr.full }}.{% if loop.last %}H{% else %}L{% endif %} {{ cr.scratch_qf }}.H ; AGG.SUM{% if loop.first %}.FIRST{% endif %} LR0 {{ cr.full }}.{% if loop.last %}H{% else %}L{% endif %} ;;
{% endfor %}
    ACTIVATE.QUANTIZE identity {{ full }} {{ cr.scratch_qf }}.H {{ cr.tmp }} LR0 ; LD.MULT.CYCLIC LR0 {{ cr.scale }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.tmp }} ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ full }} {{ cr.scratch_qf }}.H ; ACC.ADD.FIRST ;;
    LD.MULT R0 LR0 {{ cr.epsilon }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ cr.scratch_qf }}.H ; ACC.ADD ; SET LR8 CR0 ; ACTIVATE.QUANTIZE rsqrt {{ full }} {{ cr.scratch_qf }}.H {{ cr.tmp }} LR0 ;;
    INC LR8 3 ; ACTIVATE.QUANTIZE identity {{ full }} {{ cr.scratch_qf }}.H {{ cr.tmp }} LR8 ;;
    LD.MULT R0 LR8 {{ cr.tmp }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ cr.scratch_qf }}.H ; ACC.SUB ; INC LR8 1 ; ACTIVATE.QUANTIZE identity {{ full }} {{ cr.scratch_qf }}.H {{ cr.tmp }} LR8 ;;
    LD.MULT.CYCLIC LR0 {{ cr.tmp }} LR0 ; ADD LR9 LR3 LR3 ;;
    MULT.RC.VS LR0 0 LR0 {{ full }} {{ cr.scratch_qf }}.H ; ACC.ADD.FIRST ; INC LR8 1 ; ACTIVATE.QUANTIZE identity {{ full }} {{ cr.scratch_qf }}.H {{ cr.tmp }} LR8 ;;
    LD.MULT.CYCLIC LR8 {{ cr.tmp }} LR3 ;;
    DEC LR8 2 ; LD.MULT R0 LR12 CR0 ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ cr.scratch_qf }}.H ; ACC.ADD.FIRST ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ cr.scratch_qf }}.H ; ACC.ADD ;;
    LD.MULT R0 LR8 {{ cr.tmp }} ;;
    MULT.RC.VV LR3 R0 0 LR0 {{ full }} {{ cr.scratch_qf }}.H ; ACC.SUB ; INC LR8 1 ; LD.MULT R0 LR8 {{ cr.tmp }} ;;
    MULT.RC.VV LR3 R0 0 LR0 {{ full }} {{ cr.scratch_qf }}.H ; ACC.SUB ; INC LR8 1 ; ACTIVATE.QUANTIZE identity {{ full }} {{ cr.scratch_qf }}.H {{ cr.tmp }} LR8 ;;
    LD.MULT.CYCLIC LR8 {{ cr.tmp }} LR3 ;;
    LD.MULT R0 LR12 CR0 ;;
    MULT.RC.VV LR3 R0 0 LR0 {{ full }} {{ cr.scratch_qf }}.H ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ full }} {{ cr.scratch_qf }}.H {{ cr.tmp }} LR8 ;;
    LD.MULT R0 LR8 {{ cr.tmp }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ cr.scratch_qf }}.H ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ full }} {{ cr.scratch_qf }}.H {{ cr.tmp }} LR8 ;;
    LD.MULT.CYCLIC LR8 {{ cr.tmp }} LR9 ; SET LR5 CR0 ; SET LR7 CR0 ;;
{% for i in range(tiles) %}
    SET LR8 CR0 ;;
    INC LR8 {{ 8 + i }} ; LD.MULT R0 LR8 {{ cr.tmp }} ;;
    MULT.VE LR0 {{ cr.input_scale }} 0 LR0 {{ full }} {{ cr.scratch_qf }}.H ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ full }} {{ cr.scratch_qf }}.H {{ cr.tmp }} LR1 ;;
    LD.MULT R0 LR1 {{ cr.tmp }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ cr.scratch_qf }}.H ; ACC.SUB ; INC LR1 1 ; ACTIVATE.QUANTIZE identity {{ full }} {{ cr.scratch_qf }}.H {{ cr.tmp }} LR1 ;;
    LD.MULT R0 LR1 {{ cr.tmp }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ cr.scratch_qf }}.H ; ACC.ADD.FIRST ;;
    MULT.RC.VV LR9 R0 0 LR0 {{ full }} {{ cr.scratch_qf }}.H ; ACC.ADD ; DEC LR1 1 ; LD.MULT R0 LR1 {{ cr.tmp }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ cr.scratch_qf }}.H ; ACC.ADD ;;
    MULT.RC.VV LR9 R0 0 LR0 {{ full }} {{ cr.scratch_qf }}.H ; ACC.ADD ; ACTIVATE.QUANTIZE identity {{ full }} {{ cr.qf_in0 }}.L {{ cr.tmp }} LR1 ;;
    LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR3 ; ADD LR8 LR7 {{ lr.weight }} ;;
    LD.MULT R0 LR8 CR0 ;;
    MULT.RC.VV LR3 R0 0 LR0 {{ full }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    INC LR8 {{ tiles }} ; LD.MULT R0 LR8 CR0 ;;
    MULT.RC.VV LR3 R0 0 LR0 {{ full }} {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR7 1 ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.{% if loop.last %}H{% else %}L{% endif %} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
    INC LR5 1 ;;
{% endfor %}
    HALT ;;
