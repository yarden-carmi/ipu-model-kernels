{# Accumulate consecutive packed output positions, crossing channel boundaries. #}
{% macro product(slot, ra) %}
    MULT.RC.VV {{ slot }} {{ ra }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR6 {{ cr.full }}.L
{%- endmacro %}
{% macro number(reg, value) %}
    {% if value == 1 %}
    SET {{ reg }} CR1 ;;
    {% else %}
    SET {{ reg }} CR0 ;;
    {% for bit in range(value.bit_length() - 1, -1, -1) %}
    {% if not loop.first %}ADD {{ reg }} {{ reg }} {{ reg }} ;;{% endif %}
    {% if (value // 2**bit) % 2 %}INC {{ reg }} 1 ;;{% endif %}
    {% endfor %}
    {% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR10 CR0 ;;
    DEC LR5 1 ; SET LR11 CR0 ;;
    {{ number('LR15', n) }}
    INC LR11 127 ; SET LR3 CR0 ;;
    INC LR3 128 ;;
    ADD LR7 LR3 LR3 ;;
    ADD LR9 LR7 LR3 ;;
    SET LR13 CR0 ; SET LR6 CR0 ;;
    DEC LR6 1 ;
    MULT.EE LR0 CR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
channel:
    {{ number('LR12', in0_d1) }}
    SET LR4 LR13 ;;
    DEC LR4 1 ;;
{% for slot in ['LR3', 'LR7', 'LR9'] %}
    LD.MULT.CYCLIC LR4 {{ cr.w }} {{ slot }} ; INC LR4 1 ;;
{% endfor %}
    SET LR10 CR0 ;;
pixel:
    {{ number('LR8', in0_d0) }}
    SET LR2 LR10 ;;
    DEC LR2 1 ;;
batch:
    SET LR4 LR13 ; INC LR6 1 ;;
{% if (k + 127) // 128 > 32 %}
    {{ number('LR14', (k + 127) // 128) }}
{% endif %}
    INC LR4 2 ;;
{% for slot in ['LR3', 'LR7', 'LR9'] %}
    MULT.RC.VE {{ slot }} CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR6 {{ cr.full }}.L{% if loop.last and (k + 127) // 128 <= 32 %} ; LD.MULT R0 LR2 {{ cr.in0 }} ; INC LR2 1{% endif %} ;;
{% endfor %}
{% if (k + 127) // 128 <= 32 %}
{% for j in range((k + 127) // 128) %}
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
{% for i in range(3) %}
    {{ product('LR0', 'R0') }}{% if i < 2 %} ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1{% elif not loop.last or j + 1 < (k + 127) // 128 %} ; LD.MULT R0 LR2 {{ cr.in0 }} ; INC LR2 1{% endif %} ;;
{% endfor %}
{% endfor %}
{% else %}
    LD.MULT R0 LR2 {{ cr.in0 }} ; INC LR2 1 ;;
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
chunk:
{% for i in range(3) %}
    {{ product('LR0', 'R0') }}{% if i < 2 %} ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1{% else %} ; DEC LR14 1 ; BEQ LR14 CR1 chunk_done{% endif %} ;;
{% endfor %}
    LD.MULT R0 LR2 {{ cr.in0 }} ; INC LR2 1 ;;
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ; B chunk ;;
chunk_done:
{% endif %}
{% if in0_d0 > 1 %}
    {{ number('LR1', in0_d1 * ((k + 127) // 128) - ((k + 127) // 128)) }}
    ADD LR2 LR2 LR1 ;;
{% endif %}
    DEC LR8 1 ;;
    BNE LR6 LR11 check_pixel ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; SET LR6 CR0 ;;
    DEC LR6 1 ; MULT.EE LR0 CR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
check_pixel:
    BNE LR8 CR0 batch ;;
    INC LR10 {{ (k + 127) // 128 }} ; DEC LR12 1 ; BNE LR12 CR1 pixel ;;
    INC LR13 {{ 3 + 3 * ((k + 127) // 128) }} ; DEC LR15 1 ; BNE LR15 CR1 channel ;;
{% if n % 128 %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ;;
{% endif %}
    {# The cache is packed two time positions per row.  Copy each complete
       pair, then join its final position to the newly computed token. #}
    {# The key cache already has time on lanes; append the new token. #}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR1 1 ; DEC LR2 1 ;
    {{ number('LR3', in1_d1) }}
    {{ number('LR7', in1_d1 * in1_d3 // 128) }}
    {{ number('LR8', in1_d1 * in1_d3 % 128) }}
    {{ number('LR9', 128) }}
    {{ number('LR10', 127) }}
    SET LR12 CR0 ; SET LR13 CR0 ; SET LR14 CR0 ;;
    {{ number('LR13', in1_d1 * in1_d3 * (3 + 3 * ((k + 127) // 128)) ) }}
    {{ number('LR15', 127 * 2**24) }}
key_channel:
    {{ number('LR4', in1_d3) }}
key_feature:
{% if 1 < (in1_d2 + 127) // 128 <= 32 %}
    LD.MULT R0 LR2 {{ cr.in1 }} ; INC LR2 1 ;;
{% for row in range((in1_d2 + 127) // 128 - 1) %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR2 {{ cr.in1 }} ; INC LR2 1 ; INC LR1 1 ; ACTIVATE.QUANTIZE {{ act_out1 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out1 }}.L {{ cr.out1 }} LR1 ;;
{% endfor %}
{% else %}
    {{ number('LR5', (in1_d2 + 127) // 128 - 1) }}
    LD.MULT R0 LR2 {{ cr.in1 }} ; INC LR2 1 ;;
key_rows:
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ; DEC LR5 1 ; LD.MULT R0 LR2 {{ cr.in1 }} ; INC LR2 1 ; INC LR1 1 ; ACTIVATE.QUANTIZE {{ act_out1 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out1 }}.L {{ cr.out1 }} LR1 ; BNE LR5 CR1 key_rows ;;
{% endif %}
key_last:
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ; SET LR5 LR13 ; SET LR6 CR0 ;;
    MULT.EE LR0 CR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD12 LRD14 7 ;;
    DEC LR5 1 ; DEC LR6 1 ;;
    LD.MULT.CYCLIC LR5 {{ cr.w }} LR0 ; INC LR5 1 ;;
{% for i in range(3) %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR10 {{ cr.full }}.L{% if i < 2 %} ; LD.MULT.CYCLIC LR5 {{ cr.w }} LR0 ; INC LR5 1{% else %} ; LD.MULT R0 LR6 {{ cr.in0 }} ; INC LR6 1{% endif %} ;;
{% endfor %}
{% for j in range((k + 127) // 128) %}
    LD.MULT.CYCLIC LR5 {{ cr.w }} LR0 ; INC LR5 1 ;;
{% for i in range(3) %}
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR10 {{ cr.full }}.L{% if i < 2 %} ; LD.MULT.CYCLIC LR5 {{ cr.w }} LR0 ; INC LR5 1{% elif j + 1 < (k + 127) // 128 %} ; LD.MULT R0 LR6 {{ cr.in0 }} ; INC LR6 1{% endif %} ;;
{% endfor %}
{% endfor %}
    INC LR13 {{ 3 + 3 * ((k + 127) // 128) }} ; INC LR1 1 ; ACTIVATE.QUANTIZE {{ act_out1 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out1 }}.L {{ cr.out1 }} LR1 ;;
    INC LR8 1 ; DEC LR4 1 ; BNE LR4 CR1 key_feature ;;
    BNE LR8 LR9 key_no_wrap ;;
    SET LR8 CR0 ; INC LR7 1 ;;
key_no_wrap:
    DEC LR3 1 ; BNE LR3 CR1 key_channel ;;
{% for cache in [2] %}
{% set source = cr.in1 if cache == 1 else cr.in2 %}
{% set dest = cr.out1 if cache == 1 else cr.out2 %}
{% set source_q = cr.qf_in1 if cache == 1 else cr.qf_in2 %}
{% set dest_q = cr.qf_out1 if cache == 1 else cr.qf_out2 %}
{% set activation = (act_out1 | default('identity')) if cache == 1 else (act_out2 | default('identity')) %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR6 CR0 ;;
    DEC LR1 1 ; SET LR7 CR0 ; SET LR8 CR0 ;;
    {{ number('LR7', (cache * in1_d1 * in1_d3) // 128) }}
    {{ number('LR8', (cache * in1_d1 * in1_d3) % 128) }}
    {{ number('LR3', in1_d1) }}
    {{ number('LR12', (in1_d2 + 1) // 2) }}
    {{ number('LR13', in1_d2 // 2) }}
    {{ number('LR14', out1_d1 // in1_d1) }}
    {{ number('LR10', 64) }}
    {{ number('LR9', 128) }}
    SET LR11 CR1 ;; INC LR11 1 ;;
cache_channel_{{ cache }}:
    SET LR4 LR14 ;;
cache_repeat_{{ cache }}:
    SET LR2 LR6 ; SET LR5 LR13 ;;
    LD.MULT R0 LR2 {{ source }} ;;
cache_pair_{{ cache }}:
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ source_q }}.L ; ACC.ADD.FIRST ; INC LR2 1 ; LD.MULT R0 LR2 {{ source }} ; INC LR1 1 ; DEC LR5 1 ; ACTIVATE.QUANTIZE {{ activation }} {{ cr.full }}.L {{ dest_q }}.L {{ dest }} LR1 ; BNE LR5 CR1 cache_pair_{{ cache }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ source_q }}.L ; ACC.STRIDE 64 off on LR0 ; LD.MULT.CYCLIC LR7 {{ cr.out0 }} LR0 ;;
    MULT.RC.VE LR8 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_out0 }}.L ; ACC.STRIDE 64 off on LR11 ; INC LR1 1 ; ACTIVATE.QUANTIZE {{ activation }} {{ cr.full }}.L {{ dest_q }}.L {{ dest }} LR1 ;;
    DEC LR4 1 ;;
    BNE LR4 CR0 cache_repeat_{{ cache }} ;;
    ADD LR6 LR6 LR12 ; ADD LR8 LR8 LR10 ;;
    BNE LR8 LR9 cache_next_{{ cache }} ;;
    SET LR8 CR0 ; INC LR7 1 ;;
cache_next_{{ cache }}:
    DEC LR3 1 ;;
    BNE LR3 CR0 cache_channel_{{ cache }} ;;
{% endfor %}
    HALT ;;
