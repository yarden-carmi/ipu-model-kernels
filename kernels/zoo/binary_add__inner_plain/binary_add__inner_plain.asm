{# Rotate the low row digit into the high lane bits, and the selected
   lane digit into the high row bits. A radix-4 pass uses both strides. #}
{% macro exchange(stage, radix) %}
{% set src = 128 * (stage % 2) %}
{% set dst = 128 - src %}
{% set groups = 128 // radix %}
{% set slots = ['LR0', 'LR1', 'LR2', 'LR3'] %}
{% set quarters = ['LR0', 'LR8' if radix == 2 else 'LR4', 'LR8', 'LR15'] %}
    SET LR5 CR0 ; SET LR6 CR0 ; SET LR7 CR0 ;;
    INC LR5 {{ src }} ; INC LR6 {{ dst + 127 }} ; INC LR7 {{ src + 127 }} ;;
    DEC LR5 1 ; DEC LR6 {{ groups }} ;;
exchange_{{ stage }}:
    LD.MULT.CYCLIC LR5 {{ cr.tile }} LR0 ; INC LR5 1 ; DEC LR6 127 ;;
{% for digit in range(radix) %}
{% for part in range(radix) %}
    MULT.RC.VE {{ slots[part] }} CR1 0 LR0 CR15.L {{ cr.tile_config }}.H ; ACC.STRIDE 16 {{ 'on_inv' if digit % 2 else 'on' }} {{ 'off' if radix == 2 else ('on_inv' if digit >= 2 else 'on') }} {{ quarters[part] }}
{% if digit == 0 and part < radix - 1 %}
    ; LD.MULT.CYCLIC LR5 {{ cr.tile }} {{ slots[part+1] }} ; INC LR5 1
{% endif %}
{% if part == radix - 1 %}
    ; INC LR6 {{ groups }} ; ACTIVATE.QUANTIZE identity CR15.L {{ cr.tile_config }}.H {{ cr.tile }} LR6
{% if digit == radix - 1 %}
    ; BLT.S LR5 LR7 exchange_{{ stage }}
{% endif %}
{% endif %}
    ;;
{% endfor %}
{% endfor %}
{% endmacro %}

{% macro sum_row(prefetch) %}
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR6 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE identity CR15.L {{ cr.tile_config }}.H {{ cr.tile }} LR7
{% if prefetch %}
    ; ADD LR6 LR6 {{ cr.blocks }} ; INC LR7 1 ; LD.MULT R0 LR6 {{ cr.in0 }} ; BLT.S LR7 {{ cr.tile_config }}.L sum_loop
{% endif %}
    ;;
{% endmacro %}

{# After four exchanges the scratch row bits (low to high) are
   t6,c0,c4,c1,c6,c2,c3. The last exchange extracts c5 and writes
   directly to the corresponding channel's output row. #}
{% macro final_pair(channel_step, prefetch) %}
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.tile_config }}.H ; ACC.STRIDE 16 on off LR0 ; LD.MULT R1 LR5 {{ cr.tile }} ; INC LR5 1 ;;
    MULT.VE LR1 CR1 0 LR0 CR15.L {{ cr.tile_config }}.H ; ACC.STRIDE 16 on off LR8 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.tile_config }}.H ; ACC.STRIDE 16 on_inv off LR0 ; ADD LR6 LR7 LR9 ;;
    MULT.VE LR1 CR1 0 LR0 CR15.L {{ cr.tile_config }}.H ; ACC.STRIDE 16 on_inv off LR8 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6
    ; {{ 'ADD' if channel_step > 0 else 'SUB' }} LR7 LR7 {{ {1: cr.chunks, 15: 'LR2', 45: 'LR3', 79: 'LR4'}[channel_step | abs] }}
{% if prefetch %}
    ; LD.MULT R0 LR5 {{ cr.tile }} ; INC LR5 1
{% endif %}
    ;;
{% endmacro %}

{# Build a call-dependent stride without using a large LR immediate. #}
{% macro stride(reg, value) %}
    SET {{ reg }} CR0 ;;
{% if value >= 256 %}
    INC {{ reg }} {{ value // 256 }} ;;
{% for bit in range(8) %}
    ADD {{ reg }} {{ reg }} {{ reg }} ;;
{% endfor %}
{% endif %}
{% if value % 256 %}
    INC {{ reg }} {{ value % 256 }} ;;
{% endif %}
{% endmacro %}

    INC LR1 128 ; INC LR8 2 ; INC LR15 3 ;;
tile:
    SET LR6 LR13 ; SET LR7 CR0 ; SET LR4 CR1 ;;
    LD.MULT R0 LR6 {{ cr.in0 }} ; DEC LR7 1 ;;
sum_loop:
    {{ sum_row(true) }}
    INC LR7 1 ; ADD LR2 LR1 LR1 ;;
    {{ sum_row(false) }}
    ADD LR3 LR2 LR1 ;;
{% for stage in range(4) %}
    {{ exchange(stage, 4 if stage < 2 else 2) }}
{% endfor %}
    {{ stride('LR2', 15 * (out0_d1 // 128)) }}
    {{ stride('LR3', 45 * (out0_d1 // 128)) }}
    {{ stride('LR4', 79 * (out0_d1 // 128)) }}
    {{ stride('LR9', 32 * (out0_d1 // 128)) }}
    SET LR5 CR0 ; SET LR7 LR14 ;;
    DEC LR5 1 ;;
final_half:
    LD.MULT R0 LR5 {{ cr.tile }} ; INC LR5 1 ;;
{% set weights = [1, 16, 2, 64, 4] %}
{% for group in range(32) %}
{% set delta = namespace(value=0) %}
{% for i in range(5) %}
{% set delta.value = delta.value + weights[i] * (((group + 1) // (2 ** i)) % 2 - (group // (2 ** i)) % 2) %}
{% endfor %}
    {{ final_pair(delta.value + (8 if group == 31 else 0), group != 31) }}
{% endfor %}
    BLT.S LR5 {{ cr.tile_config }}.L final_half ;;
    INC LR10 1 ; INC LR14 1 ; ADD LR13 LR13 {{ cr.chunkstep }} ;;
    BLT.S LR10 {{ cr.chunks }} tile ;;
    SET LR10 CR0 ; INC LR11 1 ; INC LR12 1 ;;
    {{ stride('LR5', 127 * (out0_d1 // 128)) }}
    ADD LR14 LR14 LR5 ;;
    BGE.S LR14 {{ cr.rows }} done ;;
    BLT.S LR11 {{ cr.blocks }} next_block ;;
    SET LR11 CR0 ; ADD LR12 LR12 {{ cr.batchjump }} ;;
next_block:
    SET LR13 LR12 ; B tile ;;
done:
    HALT ;;
