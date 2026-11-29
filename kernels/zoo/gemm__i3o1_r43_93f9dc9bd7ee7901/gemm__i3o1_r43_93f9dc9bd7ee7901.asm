{% if in0_d3 == 64 %}
{# One dot per output lane; the fork's feature-major weight rows. #}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR9 CR0 ;;
    SET LR10 {{ cr.arg11 }} ; DEC LR5 1 ;;
{% set chunks = (k + 127) // 128 %}
{% set slots = ['LR0', 'LR12', 'LR13', 'LR14'] %}
{% if chunks <= 4 %}
    SET LR12 {{ cr.arg10 }} ; SET LR13 {{ cr.arg10 }} ; SET LR14 {{ cr.arg10 }} ;;
    ADD LR13 LR13 LR12 ;;
    ADD LR14 LR14 LR13 ;;
    INC LR15 2 ;;
{% endif %}
feature:
    SET LR8 CR0 ; SET LR11 {{ cr.tiles }} ;;
{% if chunks <= 4 %}
    LD.MULT R1 LR9 {{ cr.w }} ; SET LR4 LR9 ; DEC LR8 1 ;;
{% for i in range(chunks) %}
    LD.MULT.CYCLIC LR4 {{ cr.w }} {{ slots[i] }} ; INC LR4 1 ;;
{% endfor %}
tile:
    MULT.VE LR12 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; SET LR3 CR0 ; SET LR6 {{ cr.arg10 }} ; SET LR2 LR8 ;;
    DEC LR3 1 ;;
{% else %}
tile:
    LD.MULT.CYCLIC LR9 {{ cr.w }} LR0 ; SET LR2 LR8 ; SET LR3 CR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; SET LR6 {{ cr.arg10 }} ;;
{% endif %}
    BEQ LR11 CR1 last_width ;;
    B pixels ;;
last_width:
    SET LR6 {{ cr.arg15 }} ;;
pixels:
{% if chunks <= 4 %}
{% macro cached_pixel(prefetch) %}
{% for i in range(chunks) %}
    MULT.RC.VV {{ slots[i] }} R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR3 {{ cr.full }}.L {% if loop.first %}; INC LR3 1{% endif %} {% if not loop.last or prefetch %}; LD.MULT R0 LR2 {{ cr.in0 }} ; INC LR2 1{% endif %} {% if loop.last and prefetch %}; DEC LR6 1 ; BNE LR6 LR15 cached_loop{% endif %} ;;
{% endfor %}
{% endmacro %}
    LD.MULT R0 LR2 {{ cr.in0 }} ; INC LR2 1 ; BEQ LR6 CR1 cached_last ;;
cached_loop:
    {{ cached_pixel(true) }}
cached_last:
    {{ cached_pixel(false) }}
{% else %}
    SET LR4 LR9 ; SET LR7 {{ cr.arg14 }} ;;
{% if (k + 127) // 128 <= 32 %}
    LD.MULT R0 LR2 {{ cr.in0 }} ;;
{% macro dot_step(more) %}
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ; INC LR2 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR3 {{ cr.full }}.L {% if more %}; LD.MULT R0 LR2 {{ cr.in0 }}{% endif %} ;;
{% endmacro %}
{% for i in range((k + 127) // 128) %}{{ dot_step(not loop.last) }}{% endfor %}
{% else %}
dot:
    INC LR4 1 ; LD.MULT R0 LR2 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR2 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR3 {{ cr.full }}.L ; DEC LR7 1 ; BNE LR7 CR1 dot ;;
{% endif %}
    INC LR3 1 ; DEC LR6 1 ; BNE LR6 CR1 pixels ;;
{% endif %}
    DEC LR11 1 ; BEQ LR11 CR1 last ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; SET LR8 LR2 ; B tile ;;
last:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.arg9 }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; ADD LR9 LR9 {{ cr.arg13 }} ; DEC LR10 1 ; BNE LR10 CR1 feature ;;
    HALT ;;
{% else %}
{% macro mac() %}
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ; INC LR3 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR8 CR0 ;;
    SET LR10 {{ cr.arg10 }} ; DEC LR5 1 ; DEC LR8 1 ;;
row:
    SET LR4 CR0 ; SET LR6 {{ cr.tiles }} ;;
    DEC LR4 1 ;;
tile:
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ; SET LR2 LR8 ; SET LR7 CR0 ;;
    INC LR7 {{ k // 64 }} ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
chunk:
    LD.MULT R0 LR2 {{ cr.in0 }} ; SET LR3 CR0 ; INC LR2 1 ;;
    DEC LR3 1 ;;
{% for i in range(32) %}{{ mac() }}{{ mac() }}{% endfor %}
    DEC LR7 1 ; BNE LR7 CR1 chunk ;;
    ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.arg9 }} LR5 ; INC LR5 1 ;;
    LD.MULT R0 LR5 {{ cr.arg9 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_out0 }}.L ; ACC.SUB ;;
    ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.arg11 }} LR5 ; DEC LR6 1 ; DEC LR4 1 ; BNE LR6 CR1 tile ;;
    SET LR8 LR2 ; DEC LR10 1 ; BNE LR10 CR1 row ;;
{# transpose temporary rows into the required output layout #}
    SET LR10 CR0 ; SET LR11 CR0 ; SET LR12 CR0 ;;
    SET LR13 {{ cr.n }} ; SET LR6 CR0 ; SET LR1 CR0 ;;
    INC LR6 127 ; INC LR7 126 ;;
out_channel:
    SET LR14 CR0 ; SET LR15 CR0 ;;
out_block:
{% if out0_d1 % 128 %}
    BEQ LR15 {{ cr.arg13 }} out_tail ;;
{% endif %}
{% macro transpose(label, base) %}
    SET LR2 CR0 ; SET LR3 CR0 ; SET LR4 LR14 ;;
    ADD LR4 LR4 LR12 ; SET LR5 CR1 ;;
    LD.MULT R0 LR4 {{ base }} ;;
    MULT.EE LR10 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_out0 }}.L ; ACC.RESHAPE LRD0 LRD2 7 ; LD.MULT R0 LR4 {{ base }} ; ADD LR4 LR4 {{ cr.tiles }} ;;
{{ label }}:
    MULT.EE LR10 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_out0 }}.L ; ACC.RESHAPE LRD0 LRD2 7 ; LD.MULT R0 LR4 {{ base }} ; ADD LR4 LR4 {{ cr.tiles }} ; ADDBI LRD2 1 ; INC LR5 1 ; BLT.S LR5 LR7 {{ label }} ;;
    MULT.EE LR10 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_out0 }}.L ; ACC.RESHAPE LRD0 LRD2 7 ; ADDBI LRD2 1 ;;
{% endmacro %}
    {{ transpose('transpose_high', cr.arg9) }}
    ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR11 ;;
    {{ transpose('transpose_low', cr.arg11) }}
    LD.MULT.CYCLIC LR11 {{ cr.out0 }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_out0 }}.L ; ACC.ADD ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR11 ;;
    INC LR11 1 ; ADD LR14 LR14 {{ cr.arg14 }} ; INC LR15 1 ; BLT.S LR15 {{ cr.arg13 }} out_block ;;
{% if out0_d1 % 128 %}
    B next_channel ;;
{% macro transpose_tail(label, base) %}
    SET LR2 CR0 ; SET LR3 CR0 ; ADD LR4 LR14 LR12 ;;
    SET LR5 CR0 ;;
    INC LR5 {{ out0_d1 % 128 }} ;;
{{ label }}:
    LD.MULT R0 LR4 {{ base }} ;;
    MULT.EE LR10 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_out0 }}.L ; ACC.RESHAPE LRD0 LRD2 7 ;;
    ADDBI LRD2 1 ; ADD LR4 LR4 {{ cr.tiles }} ; DEC LR5 1 ; BNE LR5 CR1 {{ label }} ;;
{% endmacro %}
out_tail:
    {{ transpose_tail('tail_high', cr.arg9) }}
    ACTIVATE.QUANTIZE identity {{ cr.arg15 }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR11 ;;
    {{ transpose_tail('tail_low', cr.arg11) }}
    LD.MULT.CYCLIC LR11 {{ cr.out0 }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.arg15 }}.L {{ cr.qf_out0 }}.L ; ACC.ADD ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.arg15 }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR11 ; INC LR11 1 ;;
next_channel:
{% endif %}
    INC LR10 1 ; DEC LR13 1 ; BEQ LR10 LR6 next_tile ;;
    BNE LR13 CR0 out_channel ;;
    HALT ;;
next_tile:
    SET LR10 CR0 ; INC LR12 1 ; BNE LR13 CR0 out_channel ;;
    HALT ;;
{% endif %}
