{# GEMM, rounded residual addition, and RMS normalization. #}
{% macro load(slot) %}LD.MULT.CYCLIC LR4 {{ cr.w }} {{ slot }} ; INC LR4 1{% endmacro %}
{% macro dot(repeat=false, label='lane_loop') %}
MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR3 1{% if repeat %} ; {{ load('LR0') }} ; BLT.S LR3 LR7 {{ label }}{% endif %} ;;
{% endmacro %}
{% macro short_chunk(i, count) %}
LD.MULT R0 LR2 {{ cr.in0 }} ; INC LR2 1 ; SET LR3 CR0 ;;
DEC LR3 1 ; SET LR7 CR0 ;;
{% if count > 2 %}INC LR7 {{ count - 3 }} ;;{% endif %}
{% if count == 2 %}DEC LR7 1 ;;{% endif %}
{{ load('LR0') }} ;;
{% if count > 1 %}
lane_{{ i }}:
{{ dot(true, 'lane_' ~ i) }}
{% endif %}
{{ dot() }}
{% endmacro %}
{% for i in range(5) %}
{% if i %}INC LR14 1 ;{% endif %} LD.LUT {{ i }} CR0 LR14 ;;
{% endfor %}
SET LR0 CR0 ; SET LR1 CR0 ; SET LR5 CR0 ;;
SET LR7 {{ cr.tiles }} ; SET LR11 CR0 ; LD.MULT R0 LR11 {{ cr.norm_constants }} ;;
INC LR7 2 ; MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.scratch_qf }}.L ; ACC.ADD.FIRST ;;
ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.stats }} LR7 ; INC LR11 1 ; LD.MULT R0 LR11 {{ cr.norm_constants }} ;;
MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.scratch_qf }}.L ; ACC.ADD.FIRST ; INC LR7 1 ;;
ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.stats }} LR7 ;;
INC LR1 128 ;;
SET LR8 CR0 ; SET LR10 {{ cr.rows }} ; DEC LR5 1 ;;
SET LR12 CR0 ;;
INC LR12 127 ;;
row:
SET LR4 CR0 ; SET LR6 {{ cr.tiles }} ;;
DEC LR4 1 ;;
tile:
SET LR2 LR8 ; SET LR9 CR0 ;;
{% for i in range(((s0_k + 127) // 128) // 255) %}INC LR9 255 ;;{% endfor %}
{% if ((s0_k + 127) // 128) % 255 %}INC LR9 {{ ((s0_k + 127) // 128) % 255 }} ;;{% endif %}
DEC LR2 1 ;;
{{ load('LR0') }} ;;
MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
{% if (s0_k + 127) // 128 <= 32 %}
{% for i in range((s0_k + 127) // 128) %}
{{ short_chunk(i, [128, s0_k - i * 128] | min) }}
{% endfor %}
{% else %}
chunk:
LD.MULT R0 LR2 {{ cr.in0 }} ; INC LR2 1 ; DEC LR9 1 ;;
SET LR3 CR0 ; SET LR7 LR12 ; BNE LR9 CR0 lane_setup ;;
SET LR7 CR0 ;;
{% if (s0_k - 1) % 128 %}INC LR7 {{ (s0_k - 1) % 128 }} ;;{% endif %}
lane_setup:
DEC LR3 1 ;;
{{ load('LR0') }} ; DEC LR7 1 ; BLT.S LR7 CR0 lane_last ;;
DEC LR7 1 ;;
lane_loop:
{{ dot(true) }}
lane_last:
{{ dot() }}
BNE LR9 CR0 chunk ;;
{% endif %}
SET LR11 LR5 ;;
INC LR11 1 ;;
ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR11 ;;
LD.MULT R0 LR11 {{ cr.out0 }} ;;
MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_out0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR11 {{ cr.in1 }} ;;
MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ;;
ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR11 ;;
LD.MULT R0 LR11 {{ cr.out0 }} ; SET LR3 {{ cr.tiles }} ;;
SUB LR3 LR3 LR6 ;;
ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.stats }} LR3 ;;
LD.MULT.CYCLIC LR3 {{ cr.norm_weight }} LR1 ;;
MULT.RC.VV LR1 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_out0 }}.L ; ACC.ADD.FIRST ;;
DEC LR6 1 ;;
BEQ LR6 CR0 last_tile ;;
ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ;;
B tile ;;
last_tile:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ;;
    SET LR3 CR0 ; SET LR6 {{ cr.tiles }} ; LD.MULT.CYCLIC LR3 {{ cr.stats }} LR1 ;;
    DEC LR6 1 ;;
    MULT.VE LR0 CR0 0 LR0 {{ cr.full }}.L {{ cr.qf_out0 }}.L ; ACC.ADD.FIRST ;;
    MULT.RC.VS LR1 0 LR0 {{ cr.full }}.L {{ cr.qf_out0 }}.L ; AGG.SUM.FIRST LR0 {{ cr.full }}.L ; INC LR3 1 ;;
{% if s0_n > 128 %}
sum_tiles:
    LD.MULT.CYCLIC LR3 {{ cr.stats }} LR1 ;;
    MULT.RC.VS LR1 0 LR0 {{ cr.full }}.L {{ cr.qf_out0 }}.L ; AGG.SUM LR0 {{ cr.full }}.L ; INC LR3 1 ; BLT.S LR3 LR6 sum_tiles ;;
{% endif %}
    ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.stats }} LR3 ;;
    LD.MULT R0 LR3 {{ cr.stats }} ;;
    SET LR11 {{ cr.tiles }} ;;
    INC LR11 2 ; LD.MULT.CYCLIC LR11 {{ cr.stats }} LR0 ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ cr.full }}.L {{ cr.qf_out0 }}.L ; ACC.ADD.FIRST ; INC LR11 1 ;;
    LD.MULT R0 LR11 {{ cr.stats }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_out0 }}.L ; ACC.ADD ;;
    ACTIVATE.QUANTIZE rsqrt {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.stats }} LR3 ;;
    SET LR3 CR0 ; SUB LR11 LR5 {{ cr.tiles }} ;;
normalize_tile:
    LD.MULT.CYCLIC LR3 {{ cr.stats }} LR0 ; SET LR7 {{ cr.tiles }} ;;
    LD.MULT R0 LR7 {{ cr.stats }} ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ cr.full }}.L {{ cr.qf_out0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.stats }} LR3 ; LD.MULT.CYCLIC LR3 {{ cr.norm_weight }} LR0 ;;
    LD.MULT R0 LR3 {{ cr.stats }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_out0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR11 ; INC LR11 1 ; INC LR3 1 ; BLT.S LR3 LR6 normalize_tile ;;
    SET LR0 CR0 ;;
    SET LR7 CR0 ;;
{% for i in range(((s0_k + 127) // 128) // 255) %}INC LR7 255 ;;{% endfor %}
{% if ((s0_k + 127) // 128) % 255 %}INC LR7 {{ ((s0_k + 127) // 128) % 255 }} ;;{% endif %}
    ADD LR8 LR8 LR7 ; DEC LR10 1 ;;
BNE LR10 CR0 row ;;
HALT ;;
