{% set blocks = (in1_d1 + 127) // 128 %}
{% set pairs = out0_d3 // 2 %}
{% set direct = in0_d2 % 16 <= 3 or in0_d2 % 16 >= 13 %}
{% if blocks == 1 and in1_d1 % 4 == 0 and in0_d2 == 28 and in1_d2 == in0_d2 and out0_d3 % 2 == 0 %}
{# Transpose four channels at a time into aligned 32-lane windows.
   Scale up before the scratch store and back down on accumulation,
   so the tiny values decoded from zero rows survive the round trip. #}
    SET LR3 {{ cr.store_start }} ; SET LR4 {{ cr.store_start }} ; INC LR12 128 ;;
tile_loop:
    SET LR9 {{ cr.lanes_lo }} ; SET LR6 CR0 ; SET LR2 LR14 ;;
    ADDB LRD8 LR1 ; DEC LR2 1 ;;
transpose_x:
    SET LR5 LR6 ; SET LR11 LR13 ; LD.MULT R0 LR5 {{ cr.in1 }} ;;
{% for y in range(in1_d2) %}
    MULT.VE LR0 {{ cr.one }} 0 LR0 {{ cr.mask }}.L {{ cr.qf_in1 }}.L ; ACC.RESHAPE LRD8 LRD10 4 {% if y %}; ADDBI LRD10 1{% endif %} {% if not loop.last %}; INC LR5 {{ in1_d3 }} ; LD.MULT R0 LR5 {{ cr.in1 }}{% else %}; ACTIVATE.QUANTIZE identity {{ cr.tile_mask }}.L {{ cr.qf_in1 }}.L CR0 LR2 ; INC LR2 1 ; INC LR6 1 ; BLT.S LR6 LR15 transpose_x{% endif %} ;;
{% endfor %}
    SET LR7 LR12 ; SET LR2 CR0 ; SET LR5 CR0 ;;
    INC LR5 {{ in1_d1 - 4 }} ;;
tile_channel:
    SET LR6 LR14 ; ADD LR2 LR14 LR15 ;;
tile_pair:
    INC LR3 1 ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.mask }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR6 CR0 LR12 ; SET LR8 {{ cr.lanes_lo }} ; SET LR9 {{ cr.lanes_hi }} ;;
    MULT.RC.VE LR7 {{ cr.transpose_stride }} 0 LR0 {{ cr.mask }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; INC LR4 1 ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.store_mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; SET LR10 {{ cr.lanes_lo }} ; SET LR11 {{ cr.lanes_hi }} ;;
{% for chunk in range((in0_d2 + 7) // 8) %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.mask }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD8 LRD10 0 ; ADDBI LRD8 {{ 8 if chunk else in0_d2 }} {% if chunk %}; ADDBI LRD10 8{% endif %} {% if loop.last %}; INC LR6 1 ; LD.MULT.CYCLIC LR6 CR0 LR12{% endif %} ;;
{% endfor %}
    MULT.RC.VE LR7 {{ cr.transpose_stride }} 0 LR0 {{ cr.mask }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; INC LR4 1 ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.store_mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR6 1 ; BLT.S LR6 LR2 tile_pair ;;
    INC LR7 32 ; SET LR6 CR0 ;;
    INC LR6 255 ;;
    BLT.S LR7 LR6 tile_channel ;;
    INC LR1 4 ; BLT.S LR1 LR5 tile_loop ;;
    HALT ;;
{% elif not direct and 6 <= in0_d2 <= 32 and in1_d2 == in0_d2 and out0_d3 % 2 == 0 %}
{# Unroll y so the gather words can also set up the next packed window.
   LR3 walks packed rows and LR4 walks output rows, both across channels. #}
{% macro gather_y(second, block) %}
{% for y in range(in1_d2 - 1) %}
    MULT.EE LR1 CR1 0 LR0 {{ cr.mask }}.L {{ cr.qf_in1 }}.L ; AGG.SUM LR6 {{ cr.one }}.L ; INC LR6 1 ; ADD LR5 LR5 {{ cr.transpose_stride }} ; LD.MULT R0 LR5 {{ cr.in1 }} {% if y == 0 and not second %}; SET LR10 {{ cr.lanes_lo }}{% elif y == 1 and not second %}; SET LR11 {{ cr.lanes_hi }}{% elif y == 2 and not second %}; SET LR12 {{ cr.lanes_lo }}{% elif y == 3 and not second %}; SET LR13 {{ cr.lanes_hi }}{% elif y == 4 and not second %}; ADDBI LRD10 {{ in0_d2 }}{% elif y == 0 and second %}; INC LR2 {{ blocks }}{% elif y == 1 and second %}; INC LR8 1{% endif %} {% if loop.last and second %}; BGE.S LR8 LR9 last_pair_{{ block }}{% endif %} ;;
{% endfor %}
{% endmacro %}
{% macro finish(extra='') %}
    MULT.EE LR1 CR1 0 LR0 {{ cr.mask }}.L {{ cr.qf_in1 }}.L ; AGG.SUM LR6 {{ cr.one }}.L ; INC LR6 1 ; INC LR4 1 ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.store_mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 {{ extra }} ;;
{% endmacro %}
    SET LR3 {{ cr.store_start }} ; SET LR4 {{ cr.store_start }} ; SET LR9 CR0 ;;
    INC LR9 {{ pairs }} ; SET LR1 CR0 ; SET LR14 CR0 ;;
{% for block in range(blocks) %}
    INC LR14 {{ (128 if in1_d1 - block * 128 >= 128 else in1_d1 - block * 128) - 1 }} ;;
channel_{{ block }}:
    SET LR2 CR0 ; SET LR8 CR0 ; INC LR3 1 ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ;;
{% if block %}
    INC LR2 {{ block }} ;;
{% endif %}
pair_{{ block }}:
    SET LR5 LR2 ; SET LR6 {{ cr.store_start }} ; LD.MULT R0 LR5 {{ cr.in1 }} ; ACC.ADD.FIRST ; MULT.RC.VE LR0 CR1 0 LR0 {{ cr.mask }}.L {{ cr.qf_in0 }}.L ;;
    {{ gather_y(false, block) }}
    {{ finish('; INC LR2 ' ~ blocks) }}
{% for chunk in range((in0_d2 + 7) // 8) %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.mask }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD10 LRD12 0 {% if chunk %}; ADDBI LRD10 8 ; ADDBI LRD12 8{% else %}; SET LR5 LR2 ; SET LR6 {{ cr.store_start }}{% endif %} {% if loop.last %}; LD.MULT R0 LR5 {{ cr.in1 }}{% endif %} ;;
{% endfor %}
    {{ gather_y(true, block) }}
    {{ finish('; INC LR3 1 ; LD.MULT.CYCLIC LR3 ' ~ cr.in0 ~ ' LR0 ; BGE.S LR0 LR0 pair_' ~ block) }}
last_pair_{{ block }}:
    {{ finish() }}
    INC LR1 1 ; BLT.S LR1 LR14 channel_{{ block }} ;;
{% if not loop.last %}
    SET LR1 CR0 ; SET LR14 CR0 ;;
{% endif %}
{% endfor %}
    HALT ;;
{% else %}
{# Each in1 row holds channels, not y positions. Broadcast one channel and
   reduce one element into its y lane, keeping the sum unquantized until ReLU. #}
{% macro gather(block, x) %}
gather_{{ block }}_{{ x }}:
    MULT.EE LR1 CR1 0 LR0 {{ cr.mask }}.L {{ cr.qf_in1 }}.L ; AGG.SUM LR6 {{ cr.one }}.L ; INC LR6 1 ; ADD LR5 LR5 {{ cr.transpose_stride }} ; LD.MULT R0 LR5 {{ cr.in1 }} ; BLT.S LR6 LR7 gather_{{ block }}_{{ x }} ;;
    MULT.EE LR1 CR1 0 LR0 {{ cr.mask }}.L {{ cr.qf_in1 }}.L ; AGG.SUM LR6 {{ cr.one }}.L ; INC LR6 1 ; INC LR4 1 ; INC LR2 {{ blocks }} ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.store_mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
{% endmacro %}
{% macro seed_first() %}
    INC LR3 1 ; SET LR5 LR2 ; SET LR6 {{ cr.store_start }} ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.mask }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR5 {{ cr.in1 }} {% if not direct %}; SET LR10 {{ cr.lanes_lo }} ; SET LR11 {{ cr.lanes_hi }}{% endif %} ;;
{% endmacro %}
    SET LR3 {{ cr.store_start }} ; SET LR4 {{ cr.store_start }} ; SET LR7 CR0 ;;
    INC LR7 {{ in1_d2 - 2 }} ; SET LR9 CR0 ;;
    INC LR9 {{ pairs - 1 }} {% if direct %}; INC LR12 {{ in0_d2 }}{% endif %} ;;
{% for block in range(blocks) %}
    SET LR1 CR0 ; SET LR14 CR0 ; SET LR15 CR0 ;;
    INC LR14 {{ (128 if in1_d1 - block * 128 >= 128 else in1_d1 - block * 128) - 1 }} ; INC LR15 {{ block }} ;;
channel_{{ block }}:
    SET LR2 LR15 ; SET LR8 CR0 ;;
pair_{{ block }}:
    {{ seed_first() }}
    {{ gather(block, 0) }}
{% if direct %}
    MULT.RC.VE LR12 CR1 0 LR0 {{ cr.mask }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; SET LR5 LR2 ; SET LR6 {{ cr.store_start }} ; LD.MULT R0 LR5 {{ cr.in1 }} ;;
{% else %}
    # The second packed window can start at an illegal cyclic index.
    # Extract it into the active output lanes before gathering in1.
    SET LR12 {{ cr.lanes_lo }} ; SET LR13 {{ cr.lanes_hi }} ; ADDBI LRD10 {{ in0_d2 }} ;;
{% for chunk in range((in0_d2 + 7) // 8) %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.mask }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD10 LRD12 0 {% if chunk %}; ADDBI LRD10 8 ; ADDBI LRD12 8{% else %}; SET LR5 LR2{% endif %} {% if loop.last %}; SET LR6 {{ cr.store_start }} ; LD.MULT R0 LR5 {{ cr.in1 }}{% endif %} ;;
{% endfor %}
{% endif %}
    {{ gather(block, 1) }}
    INC LR8 1 ; BLT.S LR8 LR9 pair_{{ block }} ;;
{% if out0_d3 % 2 %}
    {{ seed_first() }}
    {{ gather(block, 2) }}
{% endif %}
    INC LR1 1 ; BLT.S LR1 LR14 channel_{{ block }} ;;
{% endfor %}
    HALT ;;
{% endif %}
