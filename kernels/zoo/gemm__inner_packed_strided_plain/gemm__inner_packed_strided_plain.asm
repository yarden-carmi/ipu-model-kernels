{% set ktiles = (s0_n + 127) // 128 %}
{% set full = cr.full ~ '.L' %}
{% set q = cr.scratch_qf ~ '.H' %}
{% for i in range(5) %}
{% if i %}INC LR6 1 ;{% endif %} LD.LUT {{ i }} CR0 LR6 ;;
{% endfor %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR8 CR0 ;;
    DEC LR5 1 ; INC LR8 {{ out0_d0 * ((out0_d1 + 15) // 16) * ((out0_d2 * 16 + 127) // 128) - 2 }} ;;
    LD.MULT R0 LR0 {{ cr.in0 }} ;;
    MULT.VE LR0 CR0 0 LR0 {{ full }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
clear_output:
    ACTIVATE.QUANTIZE identity {{ cr.full }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; BLT.S LR5 LR8 clear_output ;;
    SET LR4 CR0 ; SET LR5 CR0 ; SET LR6 CR0 ;;
    DEC LR4 1 ; INC LR6 {{ ktiles }} ;;
tile:
    SET LR2 CR0 ; SET LR7 CR0 ; SET LR9 CR0 ;;
{% for i in range(s0_k // 255) %}    INC LR7 255 ;;{% endfor %}
{% if s0_k % 255 %}    INC LR7 {{ s0_k % 255 }} ;;{% endif %}
    INC LR9 {{ in0_d3 - 2 }} ;;
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
chunk:
    LD.MULT R0 LR2 {{ cr.in0 }} ; SET LR3 CR0 ;;
    DEC LR3 1 ;;
lane:
    MULT.RC.VE LR0 LR3 0 LR0 {{ full }} {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ; INC LR3 1 ; BLT.S LR3 LR9 lane ;;
    DEC LR7 {{ in0_d3 }} ;;
    BEQ LR7 CR0 gemm_done ;;
    INC LR2 1 ; B chunk ;;
gemm_done:
    ACTIVATE.QUANTIZE identity {{ full }} {{ cr.qf_in1 }}.L {{ cr.tmp }} LR0 ; DEC LR4 1 ;;
    LD.MULT R0 LR0 {{ cr.tmp }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ;;
    LD.MULT R0 LR5 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ cr.qf_in1 }}.L ; ACC.ADD ; SET LR8 LR5 ;;
    INC LR8 8 ;;
    ACTIVATE.QUANTIZE identity {{ full }} {{ cr.qf_in1 }}.L {{ cr.tmp }} LR8 ; INC LR5 1 ; DEC LR6 1 ;;
    BNE LR6 CR0 tile ;;
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
    INC LR2 8 ; INC LR3 128 ; SET LR4 CR0 ;;
    INC LR4 1 ; SET LR5 LR2 ; LD.MULT.CYCLIC LR5 {{ cr.tmp }} LR3 ;;
{% for i in range(ktiles) %}
    MULT.RC.VS LR3 0 LR0 {{ full }} {{ cr.qf_in1 }}.L ; AGG.SUM{% if loop.first %}.FIRST{% endif %} LR0 {{ full }}{% if not loop.last %} ; INC LR5 1 ; LD.MULT.CYCLIC LR5 {{ cr.tmp }} LR3{% endif %} ;;
{% endfor %}
    SET LR10 CR0 ;; INC LR10 {{ 2 * ktiles }} ;;
    ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR0 ; LD.MULT.CYCLIC LR10 {{ cr.norm_weight }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.tmp }} ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ; SET LR6 CR0 ;;
    INC LR6 6 ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR6 ;;
    LD.MULT R0 LR6 {{ cr.tmp }} ;;
    MULT.VE LR0 {{ cr.final_scale }} 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE relu6 {{ full }} {{ q }} {{ cr.tmp }} LR6 ;;
    LD.MULT R0 LR0 {{ cr.tmp }} ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ; INC LR10 1 ; LD.MULT R0 LR10 {{ cr.norm_weight }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD ; SET LR8 CR0 ; ACTIVATE.QUANTIZE rsqrt {{ full }} {{ q }} {{ cr.tmp }} LR0 ;;
    LD.MULT.CYCLIC LR6 {{ cr.tmp }} LR3 ;;
    LD.MULT R0 LR0 {{ cr.tmp }} ;;
    MULT.RC.VV LR3 R0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR0 ;;
    LD.MULT.CYCLIC LR0 {{ cr.tmp }} LR0 ; ADD LR9 LR3 LR3 ;;
    MULT.VE LR0 CR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ; INC LR8 5 ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR8 ; SET LR5 LR2 ; LD.MULT R0 LR2 {{ cr.tmp }} ;;
    LD.MULT.CYCLIC LR8 {{ cr.tmp }} LR9 ; SET LR7 CR0 ;;
{% for i in range(ktiles) %}
    MULT.VE LR0 {{ cr.input_scale }} 0 LR0 {{ full }} {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR4 ;;
    LD.MULT R0 LR4 {{ cr.tmp }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.SUB ; INC LR4 1 ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR4 ;;
    LD.MULT R0 LR4 {{ cr.tmp }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ;;
    MULT.RC.VV LR9 R0 0 LR0 {{ full }} {{ q }} ; ACC.ADD ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ q }} ; ACC.ADD ;;
    MULT.RC.VV LR9 R0 0 LR0 {{ full }} {{ q }} ; ACC.ADD ; DEC LR4 1 ; LD.MULT R0 LR4 {{ cr.tmp }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ q }} ; ACC.ADD ;;
    MULT.RC.VV LR9 R0 0 LR0 {{ full }} {{ q }} ; ACC.ADD ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ q }} ; ACC.ADD ;;
    MULT.RC.VV LR9 R0 0 LR0 {{ full }} {{ q }} ; ACC.ADD ; ACTIVATE.QUANTIZE identity {{ full }} {{ cr.qf_norm_weight }}.L {{ cr.tmp }} LR4 ; SET LR8 LR7 ;;
    LD.MULT.CYCLIC LR4 {{ cr.tmp }} LR3 ;;
    LD.MULT R0 LR7 {{ cr.norm_weight }} ; INC LR8 {{ ktiles }} ;;
    MULT.RC.VV LR3 R0 0 LR0 {{ full }} {{ cr.qf_norm_weight }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR8 {{ cr.norm_weight }} ;;
    MULT.RC.VV LR3 R0 0 LR0 {{ full }} {{ cr.qf_norm_weight }}.L ; ACC.ADD ; SET LR8 LR7 ; INC LR7 1 ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR8 ; INC LR5 1{% if not loop.last %} ; LD.MULT R0 LR5 {{ cr.tmp }}{% endif %} ;;
{% endfor %}
    HALT ;;
