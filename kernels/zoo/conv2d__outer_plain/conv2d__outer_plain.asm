{% set q = cr.qf_in0 ~ '.L' %}
{% set full = cr.masks ~ '.L' %}
{% macro step(r,n) %}
{% for k in range(0,n|abs,255) %}
    {{ 'INC' if n > 0 else 'DEC' }} {{ r }} {{ [255,(n|abs)-k]|min }} ;;
{% endfor %}
{% endmacro %}
{% macro dot(bank) %}
    MULT.RC.VV LR0 {{ bank }} 0 LR0 {{ full }} {{ q }} ; AGG.SUM LR12 {{ full }}
{%- endmacro %}
{% macro store(ds) %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ;;
{% endmacro %}

{# Keep the channel-lane dot product, but scan columns into accumulator
   lanes. Each pair of weight digits is resident for the whole scan. #}
    {{ step('LR2', -padding) }}
    {% for i in range(padding) %}SUB LR3 LR3 {{ cr.pitch }} ;;{% endfor %}
oy:
    SET LR4 CR0 ;;
channel:
    SET LR5 CR0 ;;
    {{ step('LR5', -padding) }}
tile:
    SET LR6 LR4 ; SET LR7 LR3 ; SET LR8 LR2 ;;
    LD.MULT R0 LR6 {{ cr.weights }} ;;
    MULT.EE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ; LD.MULT R0 LR6 {{ cr.weights }} ; INC LR6 1 ;;
    MULT.EE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD ; INC LR6 1 ;;
ky:
    {% if padding %}
    BLT.S LR8 CR0 skip_row ;;
    BGE.S LR8 {{ cr.input_hw }}.L skip_row ;;
    {% endif %}
    SET LR9 LR5 ; SET LR10 LR7 ;;
    {% for i in range(chunks) %}ADD LR10 LR10 LR5 ;;{% endfor %}
kx:
    {% if chunks > 1 %}SET LR14 CR0 ;;
chunk:
    {% endif %}
    SET LR11 LR10 ; SET LR13 LR9 ; SET LR12 CR0 ;;
    {% if chunks > 1 %}ADD LR11 LR11 LR14 ;;{% endif %}
    {% if padding %}
clip_left:
    BGE.S LR13 CR0 clipped ;;
    INC LR13 {{ stride }} ; INC LR12 1 ; INC LR11 {{ stride * chunks if stride * chunks < 256 else 255 }} ;;
    {% if stride * chunks == 256 %}INC LR11 1 ;;{% endif %}
    B clip_left ;;
clipped:
    BGE.S LR13 {{ cr.input_hw }}.H skip_chunk ;;
    {% endif %}
    SET LR15 LR9 ;;
    {{ step('LR15',128 * stride) }}
    BLT.S LR15 {{ cr.input_hw }}.H scan_setup ;;
    SET LR15 {{ cr.input_hw }}.H ;;
scan_setup:
    LD.MULT R0 LR6 {{ cr.weights }} ; DEC LR12 1 ;;
    LD.MULT R1 LR6 {{ cr.weights }} ; INC LR6 1 ;;
    INC LR6 1 ;;
    LD.MULT.CYCLIC LR11 {{ cr.in0 }} LR0 ;;
    INC LR13 {{ stride }} ;;
scan:
    {% if stride * chunks < 256 %}
    {{ dot('R0') }} ; INC LR12 1 ; BGE.S LR13 LR15 scan_last ;;
    {{ dot('R1') }} ; INC LR11 {{ stride * chunks }} ; INC LR13 {{ stride }} ; LD.MULT.CYCLIC LR11 {{ cr.in0 }} LR0 ; B scan ;;
scan_last:
    {{ dot('R1') }} ;;
    {% else %}
    {{ dot('R0') }} ; INC LR12 1 ; INC LR11 255 ;;
    {{ dot('R1') }} ; BGE.S LR13 LR15 scan_last ;;
    INC LR11 1 ; INC LR13 {{ stride }} ; LD.MULT.CYCLIC LR11 {{ cr.in0 }} LR0 ; B scan ;;
scan_last:
    {% endif %}
    {% if padding %}
    B next_chunk ;;
skip_chunk:
    INC LR6 2 ;;
next_chunk:
    {% endif %}
    {% if chunks > 1 %}
    INC LR14 1 ; SET LR15 CR0 ;;
    INC LR15 {{ chunks }} ;;
    BLT.S LR14 LR15 chunk ;;
    {% endif %}
    {% if kw > 1 %}
    ADD LR15 LR5 {{ cr.window }}.L ; INC LR9 1 ; INC LR10 {{ chunks }} ;;
    BLT.S LR9 LR15 kx ;;
    {% endif %}
    {% if padding %}
    B next_row ;;
skip_row:
    ADD LR6 LR6 {{ cr.window }}.H ;;
next_row:
    {% endif %}
    {% if kh > 1 %}
    ADD LR15 LR2 {{ cr.ends }}.H ; INC LR8 1 ; ADD LR7 LR7 {{ cr.pitch }} ;;
    BLT.S LR8 LR15 ky ;;
    {% endif %}
    {% if out0_d3 > 128 %}
    BGE.S LR5 {{ cr.last_tile }} tail ;;
    {{ store(full) }}
    {{ step('LR5',128 * stride) }}
    B tile ;;
tail:
    {% endif %}
    {{ store(cr.masks ~ '.H') }}
    ADD LR4 LR4 {{ cr.block }} ;;
    BLT.S LR4 {{ cr.wend }} channel ;;
    ADD LR3 LR3 {{ cr.ystep }} ; INC LR2 {{ stride }} ;;
    BLT.S LR2 {{ cr.ends }}.L oy ;;
    HALT ;;
