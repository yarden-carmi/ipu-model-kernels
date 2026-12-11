{% macro mac(idx, scalar, acc='ACC.ADD') -%}
    MULT.RC.VE {{ idx }} {{ scalar }} 0 LR0 {{ cr.full }}.L {{ cr.qf_coeff }}.L ; {{ acc }}
{%- endmacro %}
{# The scalar advances on the coarse product; the residual uses the same lane.
   The branch shares the last residual word in each block. #}
{% macro channels(label, count) %}
    SET LR1 CR0 ; LD.MULT R0 LR5 {{ cr.in0 }} ; SET LR10 CR0 ;;
    DEC LR1 1 ; INC LR5 1 {% if count > 32 %}; INC LR10 {{ (count // 32) * 32 - 1 }} {% endif %};;
{% if count > 32 %}
{{ label }}:
{% endif %}
{% for i in range([count, 32]|min) %}
    {{ pair('; BLT.S LR1 LR10 ' ~ label if loop.last and count > 32 else '') }}
{% endfor %}
{% if count > 32 %}
{% for i in range(count % 32) %}
    {{ pair() }}
{% endfor %}
{% endif %}
{% endmacro %}
{% macro pair(branch='') %}
    {{ mac('LR0', 'LR1') }} ; LD.MULT.CYCLIC LR8 {{ cr.coeff }} LR0 ; INC LR8 1 ; INC LR1 1 ;;
    {{ mac('LR0', 'LR1') }} ; LD.MULT.CYCLIC LR8 {{ cr.coeff }} LR0 ; INC LR8 1 {{ branch }} ;;
{% endmacro %}
    SET LR0 CR0 ;;
    {% for i in range(5) %}
    LD.LUT {{ i }} {{ cr.lut }} LR0 ;;
    INC LR0 1 ;;
    {% endfor %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
    SET LR4 CR0 ;;
    DEC LR3 1 ;;
spatial:
    SET LR8 CR0 ; SET LR6 CR0 ;;
    LD.MULT.CYCLIC LR8 {{ cr.coeff }} LR0 ;;
tile:
    SET LR5 LR2 ; SET LR7 CR0 ;;
    {{ mac('LR0', 'CR1', 'ACC.ADD.FIRST') }} ; LD.MULT.CYCLIC LR8 {{ cr.coeff }} LR0 ; INC LR8 1 ;;
    {{ mac('LR0', 'CR1') }} ; LD.MULT.CYCLIC LR8 {{ cr.coeff }} LR0 ; INC LR8 1 ;;
    {% if k >= 128 %}
    {% if k >= 256 %}
    SET LR11 CR0 ;;
    INC LR11 {{ k // 128 }} ;;
chunks:
    {% endif %}
    {{ channels('full_block', 128) }}
    {% if k >= 256 %}
    INC LR7 1 ;;
    BLT.S LR7 LR11 chunks ;;
    {% endif %}
    {% endif %}
    {% if k % 128 %}
    {{ channels('tail_block', k % 128) }}
    {% endif %}
    {% if act_out0 == 'hardsigmoid' %}
    ACTIVATE.QUANTIZE relu6 {{ cr.full }}.L {{ cr.qf_coeff }}.L {{ cr.clip }} LR0 ;;
    LD.MULT.CYCLIC LR0 {{ cr.clip }} LR0 ;;
    LD.MULT R0 LR14 {{ cr.coeff }} ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_coeff }}.L ; ACC.ADD.FIRST ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_coeff }}.L ; ACC.ADD ;;
    {% else %}
    LD.MULT R0 LR14 {{ cr.coeff }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_coeff }}.L ; ACC.MAX ;;
    {% endif %}
    BLT.S LR6 {{ cr.full_tiles }} store_full ;;
    ACTIVATE.QUANTIZE generic {{ cr.last }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ; INC LR4 1 ;;
    ADD LR2 LR2 {{ cr.pitch }} ; BLT.S LR4 {{ cr.m }} spatial ;;
    HALT ;;
store_full:
    {% if act_out0 == 'hardsigmoid' %}
    LD.MULT.CYCLIC LR8 {{ cr.coeff }} LR0 ;;
    {% endif %}
    ACTIVATE.QUANTIZE generic {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ; INC LR6 1 ; BNE CR1 CR0 tile ;;
