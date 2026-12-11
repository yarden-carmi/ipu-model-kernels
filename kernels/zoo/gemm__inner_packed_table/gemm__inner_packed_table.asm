{% set samples = 32 %}
{% set silu_samples = 8 %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
    SET LR8 CR0 ; SET LR11 CR0 ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ cr.lut }} LR0 ;;
    INC LR0 1 ;;
{% endfor %}
    SET LR0 CR0 ;;
{% macro init_swish() %}
    SET LR1 CR0 ;; INC LR1 3 ;; LD.MULT R0 LR1 {{ cr.neg }} ;;
    SET LR1 CR0 ;; INC LR1 32 ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.tmp }} LR1 ;;
{% endmacro %}
{% macro number(reg, val) %}
    SET {{ reg }} CR0 ;;
{% for bit in range(30, -1, -1) if val // (2 ** bit) % 2 or val >= 2 ** (bit + 1) %}
    ADD {{ reg }} {{ reg }} {{ reg }} ;;
{% if val // (2 ** bit) % 2 %}INC {{ reg }} 1 ;;{% endif %}
{% endfor %}
{% endmacro %}
{% macro vector_gemm() %}
    LD.MULT.CYCLIC LR5 {{ cr.b }} LR0 ;;
{% for i in range(3) %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; {{ 'ACC.ADD.FIRST' if i == 0 else 'ACC.ADD' }} ; INC LR5 1{% if i < 2 %} ; LD.MULT.CYCLIC LR5 {{ cr.b }} LR0{% endif %} ;;
{% endfor %}
    SET LR4 LR12 ;;
{% set block = 128 if k > 128 else k %}
{% if k > 128 %}
    {{ number('LR7', k // 128) }}
weights_block:
{% endif %}
    {{ dot_block(block, 'main') }}
{% if k > 128 %}
    DEC LR7 1 ;;
    BLT.S CR0 LR7 weights_block ;;
{% if k % 128 %}{{ dot_block(k % 128, 'tail') }}{% endif %}
{% endif %}
{% endmacro %}
{% macro dot_block(count, label) %}
    SET LR10 LR4 ;; {# first input row of this weight block #}
{% for piece in range(3) %}
    SET LR4 LR10 ; SET LR8 CR0 ; LD.MULT R0 LR6 {{ cr.w }} ; INC LR6 1 ;;
    LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ;;
    DEC LR8 1 ;;
{% if count > 1 and count <= 32 %}
{% for i in range(count - 1) %}
    MULT.RC.VE LR0 LR8 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR8 1 ; ADD LR4 LR4 {{ cr.pitch }} ; LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ;;
{% endfor %}
{% elif count > 1 %}
    {{ number('LR9', count - 1) }}
dot_{{ label }}_{{ piece }}:
    MULT.RC.VE LR0 LR8 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR8 1 ; ADD LR4 LR4 {{ cr.pitch }} ; LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ; DEC LR9 1 ; BLT.S CR1 LR9 dot_{{ label }}_{{ piece }} ;;
{% endif %}
    MULT.RC.VE LR0 LR8 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR8 1 ; ADD LR4 LR4 {{ cr.pitch }} ;;
{% endfor %}
{% endmacro %}
{% macro pixel_gemm() %}
    {# Consume each bias component while loading the next; load the first input on the last component. #}
    LD.MULT.CYCLIC LR5 {{ cr.b }} LR0 ; SET LR4 LR2 ; SET LR7 LR9 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR5 1 ; LD.MULT.CYCLIC LR5 {{ cr.b }} LR0 ; DEC LR7 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR5 1 ; LD.MULT.CYCLIC LR5 {{ cr.b }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT R0 LR4 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR6 {{ cr.w }} LR0 ; INC LR6 1 ;;
{% if k > 1 %}
{% if k == 24 %}
{% for i in range(k - 1) %}
    MULT.RC.VE LR0 LR8 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR6 {{ cr.w }} LR0 ; INC LR6 1 ; ADD LR4 LR4 {{ cr.pitch }} ;;
    MULT.RC.VE LR0 LR8 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR6 {{ cr.w }} LR0 ; INC LR6 1 ;;
    LD.MULT R0 LR4 {{ cr.in0 }} ;;
{% endfor %}
{% else %}
tap:
    MULT.RC.VE LR0 LR8 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR6 {{ cr.w }} LR0 ; INC LR6 1 ; ADD LR4 LR4 {{ cr.pitch }} ;;
    MULT.RC.VE LR0 LR8 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR6 {{ cr.w }} LR0 ; INC LR6 1{% if (k == 16 and n == 64 or k == 32 and n == 128 or k == 64 and n == 256) and act_out0 == 'silu' %} ; DEC LR7 1{% endif %} ;;
{% if not ((k == 16 and n == 64 or k == 32 and n == 128 or k == 64 and n == 256) and act_out0 == 'silu') %}
    MULT.RC.VE LR0 LR8 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; DEC LR7 1 ; LD.MULT.CYCLIC LR6 {{ cr.w }} LR0 ; INC LR6 1 ;;
{% endif %}
    LD.MULT R0 LR4 {{ cr.in0 }} ; BLT.S CR0 LR7 tap ;;
{% endif %}
{% endif %}
    MULT.RC.VE LR0 LR8 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR6 {{ cr.w }} LR0 ; INC LR6 1 ;;
{% if k != 24 and not ((k == 16 and n == 64 or k == 32 and n == 128 or k == 64 and n == 256) and act_out0 == 'silu') %}
    MULT.RC.VE LR0 LR8 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR6 {{ cr.w }} LR0 ; INC LR6 1 ;;
{% endif %}
    MULT.RC.VE LR0 LR8 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
{% endmacro %}
{% macro activate() %}
{% if act_out0 == 'silu' %}
    SET LR1 CR0 ; SET LR4 CR0 ;;
    INC LR4 9 ;;
    LD.MULT R0 LR4 {{ cr.neg }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.MAX ; INC LR4 1 ; LD.MULT R0 LR4 {{ cr.neg }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR4 1 ; LD.MULT R0 LR4 {{ cr.neg }} ; ACTIVATE.QUANTIZE generic {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.tmp }} LR1 ;;
{% for i in range(silu_samples - 1) %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR1 1 ; ACTIVATE.QUANTIZE generic {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.tmp }} LR1 ;;
{% endfor %}
    INC LR4 1 ; LD.MULT R0 LR4 {{ cr.neg }} ; SET LR1 CR0 ;;
    LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR0 ;;
{% for i in range(silu_samples) %}
    MULT.RC.VE LR0 LR0 0 LR0 {{ cr.full }}.L {{ cr.qf_out0 }}.L ; {{ 'ACC.ADD.FIRST' if i == 0 else 'ACC.ADD' }} {% if not loop.last %}; INC LR1 1 ; LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR0 {% endif %};;
{% endfor %}
{% elif act_out0 == 'hardswish' %}
{% if in0_d3 < 8 %}
    LD.MULT R0 LR0 {{ cr.neg }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.MAX ;;
    SET LR1 CR0 ;; INC LR1 33 ;;
    ACTIVATE.QUANTIZE identity {{ cr.tail }}.H {{ cr.qf_out0 }}.L {{ cr.tmp }} LR1 ;;
    INC LR1 1 ; ACTIVATE.QUANTIZE generic {{ cr.tail }}.H {{ cr.qf_out0 }}.L {{ cr.tmp }} LR1 ;;
    SET LR4 CR0 ;; INC LR4 4 ; LD.MULT R0 LR4 {{ cr.neg }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR4 1 ; LD.MULT R0 LR4 {{ cr.neg }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.SUB ; ACTIVATE.QUANTIZE relu6 {{ cr.tail }}.H {{ cr.qf_out0 }}.L {{ cr.tmp }} LR1 ;;
    LD.MULT R0 LR1 {{ cr.tmp }} ;;
    MULT.VE LR0 {{ cr.curvature }} 0 LR0 {{ cr.full }}.L {{ cr.qf_out0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.tail }}.H {{ cr.qf_out0 }}.L {{ cr.tmp }} LR1 ;;
    LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR0 ;;
    DEC LR1 1 ; LD.MULT R0 LR1 {{ cr.tmp }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_out0 }}.L ; ACC.ADD.FIRST ;;
{% else %}
    LD.MULT R0 LR0 {{ cr.neg }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.MAX ;;
    SET LR1 CR0 ;; INC LR1 35 ;;
    ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.tmp }} LR1 ;;
    DEC LR1 2 ; ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.full }}.H {{ cr.tmp }} LR1 ;;
    SET LR4 CR0 ; SET LR1 CR0 ;; INC LR4 1 ;; LD.MULT R0 LR4 {{ cr.neg }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR4 1 ; LD.MULT R0 LR4 {{ cr.neg }} ; ACTIVATE.QUANTIZE generic {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.tmp }} LR1 ;;
{% for i in range(samples - 1) %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR1 1 ; ACTIVATE.QUANTIZE generic {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.tmp }} LR1 ;;
{% endfor %}
    SET LR1 CR0 ;; INC LR1 32 ;; LD.MULT R0 LR1 {{ cr.tmp }} ;;
    SET LR1 CR0 ; LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR0 ;;
    {# Keep the activation sum in order while issuing the next scratch read in the same word. #}
{% for i in range(samples) %}
    MULT.RC.VE LR0 LR0 0 LR0 {{ cr.full }}.L {{ cr.qf_out0 }}.L ; {{ 'ACC.ADD.FIRST' if i == 0 else 'ACC.ADD' }}{% if not loop.last %} ; INC LR1 1 ; LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR0{% endif %} ;;
{% endfor %}
    SET LR1 CR0 ;; INC LR1 34 ;; ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.tmp }} LR1 ;;
    DEC LR1 1 ; SET LR4 CR0 ;; LD.MULT R0 LR1 {{ cr.tmp }} ; INC LR4 6 ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.full }}.H ; ACC.ADD.FIRST ; LD.MULT R0 LR4 {{ cr.neg }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.full }}.H ; ACC.MAX ; ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.full }}.H {{ cr.tmp }} LR1 ;;
    LD.MULT R0 LR1 {{ cr.tmp }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.full }}.H ; ACC.SUB.FIRST ; LD.MULT R0 LR4 {{ cr.neg }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.full }}.H ; ACC.MAX ; ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.full }}.H {{ cr.tmp }} LR1 ;;
    LD.MULT R0 LR1 {{ cr.tmp }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.full }}.H ; ACC.SUB.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.full }}.H {{ cr.tmp }} LR1 ;;
    LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR0 ; INC LR1 1 ;;
    LD.MULT R0 LR1 {{ cr.tmp }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_out0 }}.L ; ACC.ADD.FIRST ; INC LR4 2 ; LD.MULT R0 LR4 {{ cr.neg }} ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ cr.full }}.L {{ cr.full }}.H ; ACC.ADD ;;
    SET LR1 CR0 ;; INC LR1 35 ; LD.MULT R0 LR1 {{ cr.tmp }} ;;
    MULT.VE LR0 {{ cr.one_sixth }} 0 LR0 {{ cr.full }}.L {{ cr.qf_out0 }}.L ; ACC.MAX ;;
{% endif %}
{% elif act_out0 != 'silu' %}
    LD.MULT R0 LR0 {{ cr.neg }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
    ACTIVATE.QUANTIZE relu6 {{ cr.full }}.L {{ cr.qf_in0 }}.L {{ cr.tmp }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.tmp }} ;;
    LD.MULT.CYCLIC LR0 {{ cr.neg }} LR0 ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.SUB ;;
{% endif %}
{% endmacro %}
{% if act_out0 == 'hardswish' %}{{ init_swish() }}{% endif %}
{% set chunks = (in0_d3 + 127) // 128 %}
{% set paired = false %}
    {{ number('LR13', in0_d0 * in0_d2) }}
{% if in0_d3 % 128 == 0 and in0_d2 % 2 and in0_d0 > 1 %}
    {{ number('LR14', in0_d2) }}
{% endif %}
vector_row:
    SET LR5 CR0 ; SET LR6 CR0 ;;
    {{ number('LR11', n) }}
    DEC LR6 1 ;;
vector_channel:
    SET LR12 LR2 ;;
    {{ number('LR15', chunks) }}
vector_chunk:
    {{ vector_gemm() }}
    {{ activate() }}
{% if paired %}
    BEQ LR14 CR0 {{ 'vector_tail' if act_out0 in ['hardswish', 'silu'] else 'vector_first' }} ;;
    ACTIVATE.QUANTIZE {{ 'identity' if act_out0 in ['hardswish', 'silu'] else 'generic' }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.tmp }} LR0 ;;
    LD.MULT.CYCLIC LR0 {{ cr.tmp }} LR0 ;;
    SET LR8 LR5 ; SET LR10 LR6 ;;
{% for i in range(0, in0_d3, 8) %}
{% if not loop.first %}
    ADDBI LRD4 8 ; ADDBI LRD6 8 ;;
{% endif %}
    {# All eight byte selectors are initialized below. #}
{% if loop.first %}
    {{ number('LR6', 1*256 + 2*65536 + 3*16777216) }}
    {{ number('LR7', 4 + 5*256 + 6*65536 + 7*16777216) }}
    SET LR4 LR6 ; SET LR5 LR7 ;;
    ADDBI LRD4 {{ in0_d3 }} ;;
{% endif %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_out0 }}.L ; ACC.RESHAPE LRD4 LRD6 0 ;;
{% endfor %}
    SET LR5 LR8 ; SET LR6 LR10 ;;
    B vector_tail ;;
{% if act_out0 not in ['hardswish', 'silu'] %}
vector_first:
    ACTIVATE.QUANTIZE generic {{ cr.tail }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    B vector_next ;;
{% endif %}
vector_tail:
    ACTIVATE.QUANTIZE identity {{ cr.tail }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
vector_next:
{% elif in0_d3 % 128 %}
    BEQ LR15 CR1 vector_tail ;;
    ACTIVATE.QUANTIZE {{ 'identity' if act_out0 in ['hardswish', 'silu'] else 'generic' }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    B vector_next ;;
vector_tail:
    ACTIVATE.QUANTIZE {{ 'identity' if act_out0 in ['hardswish', 'silu'] else 'generic' }} {{ cr.tail }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
vector_next:
{% else %}
    ACTIVATE.QUANTIZE {{ 'identity' if act_out0 in ['hardswish', 'silu'] else 'generic' }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
{% endif %}
    INC LR3 1 ; DEC LR15 1 ;;
{% if chunks > 1 %}
    BEQ LR15 CR0 vector_next_channel ;;
    INC LR12 1 ; DEC LR5 3 ;;
    {{ number('LR4', 3 * ((k + 127) // 128)) }}
    SUB LR6 LR6 LR4 ;;
    B vector_chunk ;;
vector_next_channel:
{% endif %}
    DEC LR11 1 ;;
    BLT.S CR0 LR11 vector_channel ;;
{% if paired %}
    SET LR4 CR1 ;;
    INC.MODP2 LR14 LR4 1 ; DEC LR13 1 ;;
{% if in0_d2 % 2 and in0_d0 > 1 %}
    {# A new batch always starts at the beginning of a packed pair. #}
    DEC LR12 1 ;;
{% endif %}
    BNE LR14 CR0 vector_row_continue ;;
    INC LR2 1 ;;
vector_row_continue:
{% else %}
    {{ number('LR4', chunks + (1 if in0_d3 % 128 else 0)) }}
    ADD LR2 LR2 LR4 ; DEC LR13 1 ;;
{% if in0_d3 % 128 == 0 and in0_d2 % 2 and in0_d0 > 1 %}
    DEC LR14 1 ;;
    BNE LR14 CR0 vector_no_pad ;;
    ADD LR2 LR2 LR4 ;;
    {{ number('LR14', in0_d2) }}
vector_no_pad:
{% endif %}
{% endif %}
    BLT.S CR0 LR13 vector_row ;;
    HALT ;;
{% if false %}
pixel:
    SET LR5 CR0 ; SET LR6 CR0 ;;
    DEC LR6 1 ;;
tile:
    {{ pixel_gemm() }}
    {{ activate() }}
    INC LR5 1 ;;
    BEQ LR5 {{ cr.bt }} last ;;
    ACTIVATE.QUANTIZE {{ 'identity' if act_out0 in ['hardswish', 'silu'] else 'generic' }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.stage }} LR3 ;;
    INC LR3 1 ; B tile ;;
last:
    ACTIVATE.QUANTIZE {{ 'identity' if act_out0 in ['hardswish', 'silu'] else 'generic' }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.stage }} LR3 ;;
    INC LR3 1 ; DEC LR15 1 ; INC LR8 1 ;;
    BEQ LR15 CR0 done ;;
{% if in0_d2 * in0_d3 == 1 %}
    SET LR8 CR0 ; ADD LR2 LR2 {{ cr.pitch }} ;;
{% else %}
    BLT.S LR8 LR11 pixel ;;
    SET LR8 CR0 ; INC LR2 1 ;;
{% endif %}
    BNE LR15 CR0 pixel ;;
done:
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR10 CR0 ;;
    SET LR11 CR0 ;;
transpose_row:
    SET LR9 CR0 ; SET LR3 CR0 ; SET LR13 LR11 ;;
transpose_channel:
    SET LR1 LR13 ; SET LR14 CR0 ;;
{% macro number(reg, val) %}
    SET {{ reg }} CR0 ;;
{% for bit in range(30, -1, -1) if val // (2 ** bit) % 2 or val >= 2 ** (bit + 1) %}
    ADD {{ reg }} {{ reg }} {{ reg }} ;;
{% if val // (2 ** bit) % 2 %}    INC {{ reg }} 1 ;;{% endif %}
{% endfor %}
{% endmacro %}
{% macro gather(label, count, mask) %}
    SET LR8 CR0 ; SET LR6 CR0 ; SET LR7 CR0 ;;
    {{ number('LR15', count) }}
{{ label }}:
    LD.MULT.CYCLIC LR1 {{ cr.stage }} LR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    ADDB LRD4 LR3 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_out0 }}.L ; ACC.RESHAPE LRD4 LRD6 0 ;;
    INC LR8 1 ; ADDBI LRD6 1 ; INC LR1 {{ (n + 127) // 128 }} ;;
    BLT.S LR8 LR15 {{ label }} ;;
    ACTIVATE.QUANTIZE identity {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    INC LR2 1 ;;
{% endmacro %}
{% if out0_d3 // 128 %}
transpose_chunk:
    {{ gather('transpose_full', 128, cr.full ~ '.L') }}
    ADD LR1 LR1 CR0 ;;
    INC LR14 1 ;;
    {{ number('LR15', out0_d3 // 128) }}
    BLT.S LR14 LR15 transpose_chunk ;;
{% endif %}
{% if out0_d3 % 128 %}
    {{ gather('transpose_tail', out0_d3 % 128, cr.tail ~ '.H') }}
{% endif %}
    INC LR9 1 ; INC LR3 1 ;;
    {{ number('LR15', 128) }}
    BLT.S LR3 LR15 channel_nowrap ;;
    SET LR3 CR0 ; INC LR13 1 ;;
channel_nowrap:
    {{ number('LR15', out0_d1) }}
    BLT.S LR9 LR15 transpose_channel ;;
    {{ number('LR15', out0_d3 * ((n + 127) // 128)) }}
    ADD LR11 LR11 LR15 ; INC LR10 1 ;;
    {{ number('LR15', out0_d0 * out0_d2) }}
    BLT.S LR10 LR15 transpose_row ;;
    HALT ;;
{% endif %}
