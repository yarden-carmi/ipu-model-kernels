{% set q = cr.qf_in0 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% set full = cr.full ~ '.L' %}
{% set pack = [1, 128 // out0_d3] | max %}
{% set groups = out0_d2 // pack %}
{% set rem = out0_d2 % pack %}
{% set top = 1 if padding else 0 %}
{% set bottom = 1 if (out0_d2 - 1) * stride - padding + k > in0_d2 else 0 %}
{% set left = 1 if padding else 0 %}
{% set right = 1 if (out0_d3 - 1) * stride - padding + k > in0_d3 else 0 %}
{% macro advance(reg, n) %}
{% for i in range(n // 255) %}INC {{ reg }} 255 ;;{% endfor %}
{% if n % 255 %}INC {{ reg }} {{ n % 255 }} ;;{% endif %}
{% endmacro %}

{# Each input pixel is a vector of channels. Keep its pooled vector in scratch. #}
{% macro pixel(yy, xx) %}
{% set ns = namespace(offsets=[]) %}
{% for ky in range(k) %}
{% for kx in range(k) %}
{% set dy = ky - padding if yy == 'top' else ky %}
{% set dx = kx - padding if xx == 'left' else kx %}
{% if dy >= 0 and dx >= 0 and (yy != 'bottom' or (out0_d2-1)*stride-padding+ky < in0_d2) and (xx != 'right' or (out0_d3-1)*stride-padding+kx < in0_d3) %}
{% set ns.offsets = ns.offsets + [dy * in0_d3 + dx] %}
{% endif %}
{% endfor %}
{% endfor %}
    SET LR6 LR5 ;;
    {{ advance('LR6', ns.offsets[0]) }}
    LD.MULT R0 LR6 {{ cr.in0 }} ;;
{% for off in ns.offsets %}
    MULT.VE LR8 CR1 0 LR8 {{ full }} {{ q }} ; ACC.MAX{% if loop.first %}.FIRST{% endif %}{% if not loop.last %} ; INC LR6 {{ ns.offsets[loop.index] - off }} ; LD.MULT R0 LR6 {{ cr.in0 }}{% else %} ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.pooled }} LR7 ; INC LR7 1{% endif %} ;;
{% endfor %}
{% endmacro %}

{% macro poolrow(yy, tag) %}
    SET LR5 LR0 ;;
{% if left %}
    {{ pixel(yy, 'left') }}
    INC LR5 {{ stride - padding }} ;;
{% endif %}
{% set middle = out0_d3 - left - right %}
{% if middle > 0 %}
    SET LR9 CR0 ; SET LR11 CR0 ;;
    INC LR11 {{ middle - 1 }} ;;
pool_x_{{ tag }}:
    {{ pixel(yy, 'middle') }}
    INC LR5 {{ stride }} ; INC LR9 1 {% if middle > 1 %}; BLT.S LR9 LR11 pool_x_{{ tag }}{% endif %} ;;
{% endif %}
{% if right %}{{ pixel(yy, 'right') }}{% endif %}
{% endmacro %}

{% macro gather(n, tag) %}
    SET LR7 CR0 ; SET LR9 CR0 ; LD.MULT R0 LR5 {{ cr.pooled }} ;;
    DEC LR7 1 ; INC LR9 {{ n - 2 }} ;;
gather_{{ tag }}:
    MULT.EE LR4 CR1 0 LR8 {{ full }} {{ q }} ; AGG.SUM.FIRST LR7 {{ cr.one }}.L ; INC LR7 1 ; INC LR5 1 ; LD.MULT R0 LR5 {{ cr.pooled }} {% if n > 1 %}; BLT.S LR7 LR9 gather_{{ tag }}{% endif %} ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {% if n == pack * out0_d3 %}{{ cr.tail }}.L{% else %}{{ cr.tail }}.H{% endif %} {{ qo }} {{ cr.out0 }} LR1 ; INC LR1 1 ;;
{% endmacro %}

    SET LR8 CR0 ; SET LR13 CR0 ; SET LR1 CR0 ;;
    DEC LR1 1 ; SET LR3 CR0 ;;
batch:
    SET LR0 LR13 ; SET LR7 CR0 ;;
    DEC LR7 1 ;;
{% if top %}
    {{ poolrow('top', 'top') }}
    {{ advance('LR0', (stride-padding)*in0_d3) }}
{% endif %}
{% set middle_rows = out0_d2 - top - bottom %}
{% if middle_rows > 0 %}
    SET LR2 CR0 ; SET LR12 CR0 ;;
    INC LR12 {{ middle_rows - 1 }} ;;
pool_y:
    {{ poolrow('middle', 'middle') }}
    {{ advance('LR0', stride*in0_d3) }}
    INC LR2 1 {% if middle_rows > 1 %}; BLT.S LR2 LR12 pool_y{% endif %} ;;
{% endif %}
{% if bottom %}{{ poolrow('bottom', 'bottom') }}{% endif %}
    SET LR4 CR0 ;;
channel:
    SET LR5 CR0 ; SET LR10 CR0 ;;
{% if groups > 0 %}
gather_groups:
    {{ gather(pack * out0_d3, 'full') }}
    INC LR10 1 {% if groups > 1 %}; BLT.S LR10 {{ cr.groups_end }} gather_groups{% endif %} ;;
{% endif %}
{% if rem %}{{ gather(rem * out0_d3, 'rem') }}{% endif %}
    INC LR4 1 ; BLT.S LR4 {{ cr.channels_end }} channel ;;
    ADD LR13 LR13 {{ cr.batch_step }} ; INC LR3 1 ; BLT.S LR3 {{ cr.batch_end }} batch ;;
    HALT ;;
