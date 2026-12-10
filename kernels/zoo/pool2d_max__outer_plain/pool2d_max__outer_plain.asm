{% set q = cr.qf_in0 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% set act = act_out0 | default('identity') %}
{% set seg = (in0_d1 + 127) // 128 %}
{% macro adjust(reg, amount) %}
{% for i in range(0, amount | abs, 255) %}
    {{ 'INC' if amount > 0 else 'DEC' }} {{ reg }} {{ [255, (amount | abs) - i] | min }} ;;
{% endfor %}
{% endmacro %}
{% macro tap(ky, kx, id) %}
    SET LR5 LR3 ; SET LR6 LR2 ;;
    {{ adjust('LR5', ky) }}
    {{ adjust('LR6', kx) }}
    BLT.S LR5 CR0 skip_{{id}} ;;
    BGE.S LR5 {{ cr.h }} skip_{{id}} ;;
    BLT.S LR6 CR0 skip_{{id}} ;;
    BGE.S LR6 {{ cr.w }} skip_{{id}} ;;
    SET LR7 LR0 ;;
    {% for s in range(seg) %}ADD LR7 LR7 LR6 ;;{% endfor %}
    {{ adjust('LR7', ky * in0_d3 * seg) }}
    LD.MULT R0 LR7 {{ cr.in0 }} ; SET LR5 CR0 ; BGE.S LR8 CR1 max_{{id}} ;;
    MULT.EE LR10 CR1 0 LR5 {{ cr.one }}.L {{ q }} ; AGG.MAX.FIRST LR4 {{ cr.one }}.L ; INC LR8 1 ;;
    BEQ CR0 CR0 skip_{{id}} ;;
max_{{id}}:
    MULT.EE LR10 CR1 0 LR5 {{ cr.one }}.L {{ q }} ; AGG.MAX LR4 {{ cr.one }}.L ;;
skip_{{id}}:
{% endmacro %}
    SET LR10 CR0 ; SET LR12 CR0 ; SET LR9 CR0 ;;
    SET LR15 CR0 ;;
channel:
    SET LR11 CR0 ;;
batch:
    SET LR0 LR15 ; SET LR3 CR0 ; SET LR13 CR0 ;;
    SET LR4 CR0 ; SET LR9 CR0 ;;
    {{ adjust('LR0', -padding * in0_d3 * seg) }}
    {{ adjust('LR3', -padding) }}
row:
    SET LR2 CR0 ; SET LR14 CR0 ;;
    {{ adjust('LR2', -padding) }}
    {{ adjust('LR14', -out0_d3) }}
pixel:
    {% if padding == 0 %}
    SET LR7 LR0 ; SET LR8 CR0 ;;
    {% for s in range(seg) %}ADD LR7 LR7 LR2 ;;{% endfor %}
    {% for ky in range(k) %}
    {% for kx in range(k) %}
    LD.MULT R0 LR7 {{ cr.in0 }} ;;
    {% set step = 0 if loop.last and ky == k - 1 else (seg if not loop.last else (in0_d3 - k + 1) * seg) %}
    MULT.EE LR10 CR1 0 LR8 {{ cr.one }}.L {{ q }} ; AGG.MAX{{ '.FIRST' if ky == 0 and kx == 0 else '' }} LR4 {{ cr.one }}.L {% if 0 < step <= 255 %}; INC LR7 {{ step }}{% endif %} ;;
    {% if step > 255 %}{{ adjust('LR7', step) }}{% endif %}
    {% endfor %}
    {% endfor %}
    {% else %}
    SET LR8 CR0 ;;
    {% for ky in range(k) %}{% for kx in range(k) %}{{ tap(ky, kx, ky ~ '_' ~ kx) }}{% endfor %}{% endfor %}
    {% endif %}
    INC LR2 {{ stride }} ; INC LR4 1 ; INC LR14 1 ;;
    BLT.S LR4 {{ cr.limit }} no_full_store ;;
    ACTIVATE.QUANTIZE {{ act }} {{ cr.full }}.L {{ qo }} {{ cr.out0 }} LR12 ;;
    INC LR12 1 ; SET LR4 CR0 ;;
no_full_store:
    BLT.S LR14 CR0 pixel ;;
    {{ adjust('LR0', stride * in0_d3 * seg) }}
    INC LR3 {{ stride }} ; INC LR13 1 ; INC.MODP2 LR9 CR1 2 ;;
    BNE LR9 CR0 not_group_end ;;
    {% if (4 * out0_d3) % 128 %}
    ACTIVATE.QUANTIZE {{ act }} {{ cr.tail }}.L {{ qo }} {{ cr.out0 }} LR12 ;;
    INC LR12 1 ; SET LR4 CR0 ;;
    {% endif %}
not_group_end:
    BLT.S LR13 {{ cr.last_y }} row ;;
    ADD LR15 LR15 {{ cr.input_plane }} ; INC LR11 1 ;;
    BLT.S LR11 {{ cr.in0_d0 }} batch ;;
rewind_batch:
    SUB LR15 LR15 {{ cr.input_plane }} ; DEC LR11 1 ;;
    BLT.S CR0 LR11 rewind_batch ;;
    INC LR10 1 ;;
    {% if in0_d1 > 128 %}
    BLT.S LR10 {{ cr.full }} channel ;;
    SET LR10 CR0 ; INC LR15 1 ;;
    {% endif %}
    BLT.S LR10 {{ cr.channels }} channel ;;
    HALT ;;
