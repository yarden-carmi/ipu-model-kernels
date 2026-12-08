{% set qi = cr.qf_in0 ~ '.L' %}
{% set full = cr.full ~ '.L' %}
{% set ib = (in0_d1 + 127) // 128 %}
{% set pack = 128 // out0_d2 %}
{% macro step(r,n) %}
{% for k in range(0,n|abs,255) %}
    {{ 'INC' if n > 0 else 'DEC' }} {{ r }} {{ [255,n|abs-k]|min }} ;;
{% endfor %}
{% endmacro %}

{# Hold both weight digits across the whole packed tile. Walk input rows
   by their physical Y pitch and reduce straight into the final output lane. #}
{% macro tap(y,x) %}
{% set tag = y ~ '_' ~ x %}
{% set dy = y - padding %}
{% set dx = x - padding %}
{% set lo = [0, (-dy + stride - 1) // stride]|max %}
{% set hi = [out0_d2, (in0_d2 - dy + stride - 1) // stride]|min %}
{% if hi > lo %}
    SET LR12 LR0 ; SET LR6 LR2 ;;
{% if ib > 1 %}
    INC LR12 {{ ib }} ;;
{% endif %}
    {{ step('LR6', dx * ib) }}
{% for i in range(lo * stride + dy) %}
    ADD LR6 LR6 {{ cr.pitch }} ;;
{% endfor %}
chunk_{{tag}}:
    LD.MULT R0 LR11 {{ cr.weights }} ; SET LR5 LR4 ; SET LR13 LR0 ;;
    LD.MULT R1 LR11 {{ cr.weights }} ; INC LR11 1 ; SET LR7 LR6 ;;
    INC LR11 1 ;;
col_{{tag}}:
{% if dx < 0 %}
    BLT.S LR5 CR1 next_{{tag}} ;;
{% endif %}
{% if (out0_d3 - 1) * stride + dx >= in0_d3 %}
{% if dx == 1 %}
    BGE.S LR5 {{ cr.limits }}.H next_{{tag}} ;;
{% else %}
    SET LR8 LR5 ;;
    {{ step('LR8',dx) }}
    BLT.S {{ cr.limits }}.H LR8 next_{{tag}} ;;
{% endif %}
{% endif %}
    SET LR8 LR7 ; SET LR9 LR13 ; SET LR10 LR13 ;;
    {{ step('LR9',lo-1) }}
    {{ step('LR10',hi-2) }}
    LD.MULT.CYCLIC LR8 {{ cr.in0 }} LR0 ;;
{% if hi-lo > 1 %}
dot_{{tag}}:
    MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ qi }} ; AGG.SUM LR9 {{ full }} ; INC LR9 1 ; ADD LR8 LR8 {{ cr.y_step }} ;;
    MULT.RC.VV LR0 R1 0 LR0 {{ full }} {{ qi }} ; AGG.SUM LR9 {{ full }} ; LD.MULT.CYCLIC LR8 {{ cr.in0 }} LR0 ; BLT.S LR9 LR10 dot_{{tag}} ;;
{% endif %}
    MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ qi }} ; AGG.SUM LR9 {{ full }} ; INC LR9 1 ;;
    MULT.RC.VV LR0 R1 0 LR0 {{ full }} {{ qi }} ; AGG.SUM LR9 {{ full }} ;;
next_{{tag}}:
    INC LR5 {{ stride }} ; INC LR13 {{ out0_d2 }} ; ADD LR7 LR7 {{ cr.steps }}.L ;;
    BLT.S LR5 LR3 col_{{tag}} ;;
{% if ib > 1 %}
    INC LR6 1 ; DEC LR12 1 ; BLT.S CR1 LR12 chunk_{{tag}} ;;
{% endif %}
{% else %}
    INC LR11 {{ 2 * ib }} ;;
{% endif %}
{% endmacro %}

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR14 CR0 ;;
    SET LR15 CR0 ;;
channel:
    SET LR2 LR0 ; SET LR4 LR0 ;;
tile:
    SET LR11 LR1 ; SET LR3 LR4 ; LD.MULT R0 LR1 {{ cr.weights }} ;;
    ADD LR3 LR3 {{ cr.steps }}.H ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; LD.MULT R0 LR11 {{ cr.weights }} ; INC LR11 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR11 1 ;;
    BLT.S LR3 {{ cr.limits }}.L tile_ready ;;
    SET LR3 {{ cr.limits }}.L ;;
tile_ready:
{% for y in range(kh) %}
{% for x in range(kw) %}
    {{ tap(y,x) }}
{% endfor %}
{% endfor %}
{% if out0_d3 % pack %}
    BGE.S LR3 {{ cr.limits }}.L store_tail ;;
{% endif %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.outds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR14 ;;
{% if out0_d3 % pack %}
    B advance ;;
store_tail:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.outds }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR14 ;;
advance:
{% endif %}
    SET LR4 LR3 ; ADD LR2 LR2 {{ cr.tile_rows }} ; INC LR14 1 ; BLT.S LR3 {{ cr.limits }}.L tile ;;
    SET LR1 LR11 ; INC LR15 1 ;;
    BLT.S LR15 {{ cr.out0_d1 }} channel ;;
    HALT ;;
