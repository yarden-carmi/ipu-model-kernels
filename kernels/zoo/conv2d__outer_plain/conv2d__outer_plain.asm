{% set chunks = (in0_d1 + 127) // 128 %}
{% set tail = (out0_d1 - 1) % 128 + 1 %}
{% set unroll = 16 if tail % 16 == 0 else (8 if tail % 8 == 0 else (4 if tail % 4 == 0 else 1)) %}
{% set full = cr.full ~ '.L' %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% macro step(r, n) %}
{% for i in range(0, n|abs, 255) %}
    {{ 'INC' if n > 0 else 'DEC' }} {{ r }} {{ [255,n|abs-i]|min }} ;;
{% endfor %}
{% endmacro %}

{# The input stays in one cyclic slot across a whole output-channel panel.
   The R0 load is pipelined across both weight digits and across taps. #}
{% macro dot(y,x) %}
{% set tag = y ~ '_' ~ x %}
{% set check = padding or (out0_d3-1)*stride+x >= in0_d3 %}
{% if check and (x < padding or (out0_d3-1)*stride+x-padding >= in0_d3) %}
{% if x == 0 or x == 2 %}
{% set coord = 'LR3' %}
{% else %}
    SET LR11 LR3 ;; INC LR11 {{ x }} ;;
{% set coord = 'LR11' %}
{% endif %}
{% if x < padding %}    BLT.S {{ coord }} CR0 skip_{{ tag }} ;;{% endif %}
{% if (out0_d3-1)*stride+x-padding >= in0_d3 %}    BGE.S {{ coord }} {{ cr.edge if x == 2 else cr.hw }}.H skip_{{ tag }} ;;{% endif %}
{% endif %}
{% if chunks > 1 %}    SET LR9 CR0 ;;
chunk_{{ tag }}:
{% endif %}
    INC LR6 1 ; LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR0 ; SET LR7 {{ cr.full }}.H ;;
dots_{{ tag }}:
{% for i in range(unroll) %}
    MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ qi }} ; AGG.SUM LR7 {{ full }} ; INC LR7 1 ; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.weights }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ qi }} ; AGG.SUM LR7 {{ full }} ; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.weights }}{% if loop.last %} ; BLT.S LR7 LR8 dots_{{ tag }}{% endif %} ;;
{% endfor %}
{% if chunks > 1 %}    INC LR9 1 ; BLT.S LR9 {{ cr.panel }}.H chunk_{{ tag }} ;;{% endif %}
{% if check and (x < padding or (out0_d3-1)*stride+x-padding >= in0_d3) %}
    B next_{{ tag }} ;;
skip_{{ tag }}:
    ADD LR1 LR1 LR12 ; INC LR6 {{ chunks }} ; LD.MULT R0 LR1 {{ cr.weights }} ;;
next_{{ tag }}:
{% endif %}
{% endmacro %}

{% macro row(y) %}
{% set low = y < padding %}
{% set high = (out0_d2-1)*stride+y-padding >= in0_d2 %}
{% if low or high %}
{% if y == 1 %}    SET LR11 LR4 ;; INC LR11 {{ y }} ;;{% endif %}
{% set coord = 'LR11' if y == 1 else 'LR4' %}
{% if low %}    BLT.S {{ coord }} CR0 skip_y{{ y }} ;;{% endif %}
{% if high %}    BGE.S {{ coord }} {{ cr.edge if y == 2 else cr.hw }}.L skip_y{{ y }} ;;{% endif %}
{% endif %}
{% for x in range(kw) %}{{ dot(y,x) }}{% endfor %}
{% if low or high %}
    B next_y{{ y }} ;;
skip_y{{ y }}:
{% for x in range(kw) %}    ADD LR1 LR1 LR12 {% if loop.last %}; INC LR6 {{ kw * chunks }} ; LD.MULT R0 LR1 {{ cr.weights }}{% endif %} ;;{% endfor %}
next_y{{ y }}:
{% endif %}
{% if y + 1 < kh %}    {{ step('LR6', (in0_d3-kw)*chunks) }}{% endif %}
{% endmacro %}

    SET LR0 CR0 ; SET LR2 CR0 ; SET LR4 CR0 ;;
    SET LR5 {{ cr.full }}.H ;;
{% if out0_d1 <= 128 %}    SET LR8 {{ cr.limits }}.H ; SET LR12 {{ cr.blocks }}.L ;;{% endif %}
    {{ step('LR2', -1-padding*(in0_d3+1)*chunks) }}
    {{ step('LR4', -padding) }}
output_y:
    SET LR3 CR0 ;;
    {{ step('LR3', -padding) }}
output_x:
    SET LR1 CR0 ; SET LR10 CR0 ;;
{% if out0_d1 > 128 %}
output_block:
    SET LR8 {{ cr.limits }}.L ; SET LR12 {{ cr.panel }}.L ; BLT.S LR10 {{ cr.blocks }}.H block_ready ;;
{% endif %}
{% if out0_d1 > 128 %}    SET LR8 {{ cr.limits }}.H ; SET LR12 {{ cr.blocks }}.L ;;{% endif %}
block_ready:
    SET LR6 LR2 ; MULT.VE LR0 CR0 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.weights }} ;;
{% for y in range(kh) %}{{ row(y) }}{% endfor %}
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.weights }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR1 1 ;;
{% if out0_d1 > 128 %}
    BGE.S LR10 {{ cr.blocks }}.H tail_store ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ full }} {{ qo }} {{ cr.out0 }} LR5 ; INC LR10 1 ; INC LR5 1 ; B output_block ;;
tail_store:
{% endif %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ qo }} {{ cr.out0 }} LR5 ; INC LR5 1 ; INC LR2 {{ stride * chunks }} ; INC LR3 {{ stride }} ; BLT.S LR3 {{ cr.ends }}.L output_x ;;
    ADD LR2 LR2 {{ cr.row_delta }} ; INC LR4 {{ stride }} ; BLT.S LR4 {{ cr.ends }}.H output_y ;;
    HALT ;;
