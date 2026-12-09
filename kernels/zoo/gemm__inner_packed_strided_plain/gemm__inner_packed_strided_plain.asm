{% if false %}
{# LR8:LR9 is the merge cursor (physical row, logical lane minus one).
   Restart each output tile from that cursor and skip physical padding. #}
{% macro load_weight(slot) -%}
LD.MULT.CYCLIC LR4 {{ cr.w }} {{ slot }} ; INC LR4 1
{%- endmacro %}
{% macro mac(slot, scalar, first=false) -%}
MULT.RC.VE {{ slot }} {{ scalar }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{% if first %}.FIRST{% endif %}
{%- endmacro %}
{% macro dot(scalar, first=false) %}
{# The first plane is already loaded. Each MAC loads the following plane;
   the last MAC may overwrite its own slot because MULT reads before LOAD. #}
{% for p in range(2) %}
    {{ mac('LR1' if p % 2 else 'LR0', scalar, first and p == 0) }} ; {{ load_weight('LR1' if p == 0 else 'LR0') }}{% if not first and p == 0 %} ; INC LR3 1 ; DEC LR7 1{% endif %} ;;
{% endfor %}
{% endmacro %}
{% macro store(ds) %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 {{ cr.slot }} ; SET LR5 CR0 ;;
    SET LR8 CR0 ; SET LR9 CR0 ; SET LR10 {{ cr.rows }} ;;
    DEC LR9 1 ;;
row:
    SET LR4 CR0 ; SET LR6 {{ cr.tiles }} ;;
    DEC LR4 1 ;;
    {{ load_weight('LR0') }} ;;
tile:
    SET LR2 LR8 ; SET LR3 LR9 ; SET LR7 {{ cr.k }} ;;
    {{ dot('CR1', true) }}
load_input:
    LD.MULT R0 LR2 {{ cr.in0 }} ;;
{% for i in range(32) %}
{% for j in range(2) %}
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; {{ load_weight('LR1') }} ; INC LR3 1 ;;
    MULT.RC.VE LR1 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; {{ load_weight('LR0') }} ;;
{% endfor %}
{% endfor %}
    INC LR2 1 ; SET LR3 CR0 ; SUB LR7 LR7 {{ cr.in0_d3 }} ;;
    DEC LR3 1 ; BNE LR7 CR0 load_input ;;
store_tile:
    DEC LR6 1 ;;
    BEQ LR6 CR0 last_tile ;;
    {{ store(cr.full) }}
    INC LR5 1 ; B tile ;;
last_tile:
    {{ store(cr.tail) }}
    INC LR5 1 ; SET LR8 LR2 ; SET LR9 LR3 ;;
    DEC LR10 1 ;;
    BNE LR10 CR0 row ;;
    HALT ;;
{% else %}
{% set packed_width = in0_d3 * 2 %}
{% set fast = k % packed_width == 0 and packed_width in [64, 128] %}
{% macro load_weight() %}
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1
{%- endmacro %}
{% macro store(ds, end_row=false) %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1{% if end_row and fast %} ; SET LR8 LR2 ; DEC LR10 1{% endif %} ;;
{% endmacro %}
{% macro padding() %}
{% set extra = ((out0_d1 + 15) // 16 * 16 - out0_d1) * ((out0_d2 + 127) // 128) %}
{% if extra > 0 %}
{% for block in range((extra + 31) // 32) %}
{% for i in range([32, extra - block * 32] | min) %}
    ACTIVATE.QUANTIZE identity {{ cr.empty }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ;;
{% endfor %}
{% endfor %}
{% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR8 CR0 ;;
    DEC LR5 1 ; SET LR10 {{ cr.rows }} ; SET LR12 {{ cr.minusone }} ;;
row:
    SET LR4 {{ cr.minusone }} ; SET LR6 {{ cr.tiles }} ;;
    {{ load_weight() }} ;;
{% if fast and (n + 127) // 128 <= 2 %}
{% for t in range((n + 127) // 128) %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; {{ load_weight() }} ; SET LR2 LR8 ; SET LR7 {{ cr.k }} ;;
chunk_unrolled_{{ t }}:
    LD.MULT R0 LR2 {{ cr.in0 }} ; SET LR3 {{ cr.minusone }} ;;
{% for i in range(packed_width // 4) %}
{% for j in range(4) %}
{% set idx = i * 4 + j %}
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; {{ load_weight() }} ; INC LR3 1 {% if idx == packed_width - 3 %}; DEC LR7 {{ packed_width }}{% elif idx == packed_width - 2 %}; INC LR2 1{% elif idx == packed_width - 1 %}; BNE LR7 CR0 chunk_unrolled_{{ t }}{% endif %} ;;
{% endfor %}
{% endfor %}
    {{ store(cr.tail if t == (n + 127) // 128 - 1 else cr.full, t == (n + 127) // 128 - 1) }}
{% endfor %}
    BNE LR10 CR0 row ;;
    {{ padding() }}
    HALT ;;
{% else %}
tile:
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; {{ load_weight() }} ; SET LR2 LR8 ; {% if fast %}SET LR7 {{ cr.k }}{% else %}SET LR3 LR11{% endif %} ;;
{% if not fast %}
    SET LR7 {{ cr.k }} ;;
{% endif %}
chunk:
{% if fast %}
    LD.MULT R0 LR2 {{ cr.in0 }} ; SET LR3 {{ cr.minusone }} ;;
{% else %}
    LD.MULT R0 LR2 {{ cr.in0 }} ; DEC LR3 1 ;;
{% endif %}
{% if fast %}
{% macro fastmac(i) %}
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; {{ load_weight() }} ; INC LR3 1 {% if i == packed_width - 3 %}; DEC LR7 {{ packed_width }}{% elif i == packed_width - 2 %}; INC LR2 1{% elif i == packed_width - 1 %}; BNE LR7 CR0 chunk{% endif %} ;;
{% endmacro %}
{% for i in range(packed_width // 4) %}{{ fastmac(i * 4) }}{{ fastmac(i * 4 + 1) }}{{ fastmac(i * 4 + 2) }}{{ fastmac(i * 4 + 3) }}{% endfor %}
{% else %}
lane:
{% if k % in0_d3 == 0 and in0_d3 % 2 == 0 %}
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; {{ load_weight() }} ; INC LR3 1 ;;
{% endif %}
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; {{ load_weight() }} ; INC LR3 1 {% if k % in0_d3 == 0 %}; BNE LR3 {{ cr.last_lane }} lane{% else %}; DEC LR7 1 ; BEQ LR3 {{ cr.last_lane }} advance{% endif %} ;;
{% if k % in0_d3 != 0 %}
    BNE LR7 CR0 lane ;;
    INC LR3 1 ; B finish ;;
advance:
{% endif %}
    INC LR2 1 ; SET LR3 CR0 {% if k % in0_d3 == 0 %}; SUB LR7 LR7 {{ cr.in0_d3 }}{% endif %} ;;
    BNE LR7 CR0 chunk ;;
{% endif %}
finish:
    DEC LR6 1 ; BEQ LR6 CR1 last_tile ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; B tile ;;
last_tile:
    {{ store(cr.tail, true) }}
{% if not fast %}
    SET LR8 LR2 ; SET LR11 LR3 ; DEC LR10 1 ;;
{% endif %}
    BNE LR10 CR0 row ;;
    {{ padding() }}
    HALT ;;
{% endif %}
{% endif %}
