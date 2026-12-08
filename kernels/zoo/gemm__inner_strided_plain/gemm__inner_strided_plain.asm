{% if n % 128 != 0 and k % (2 * in0_d3) == 0 and in0_d2 % 2 == 0 %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR8 CR0 ;;
    DEC LR5 1 ;;
    SET LR9 {{ cr.rows }} ; SET LR10 {{ cr.last_lane }} ; SET LR11 CR0 ;;
    SET LR6 CR0 ;;
    DEC LR6 1 ;;
output_lane:
    SET LR4 LR11 ; SET LR2 LR8 ; SET LR7 {{ cr.tiles }} ;;
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ;;
{% if k // (2 * in0_d3) <= 32 %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR5 {{ cr.full }}.L ; INC LR5 1 ; INC LR4 1 ; LD.MULT R0 LR4 {{ cr.w }} ;;
{% for i in range(k // (2 * in0_d3)) %}
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.tail }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR5 {{ cr.tail }}.L ; INC LR2 1{% if not loop.last %} ; INC LR4 1 ; LD.MULT R0 LR4 {{ cr.w }}{% endif %} ;;
{% endfor %}
{% else %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR5 {{ cr.full }}.L ; INC LR5 1 ; INC LR4 1 ;;
dot_chunk:
    LD.MULT R0 LR4 {{ cr.w }} ;;
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.tail }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR5 {{ cr.tail }}.L ; INC LR4 1 ; INC LR2 1 ; DEC LR7 1 ; BNE LR7 CR1 dot_chunk ;;
{% endif %}
    DEC LR10 1 ; BNE LR10 CR1 same_row ;;
    SET LR10 {{ cr.last_lane }} ; SET LR11 CR0 ; SET LR8 LR2 ;;
    DEC LR9 1 ; B row_done ;;
same_row:
    ADD LR11 LR11 LR15 ;;
row_done:
    BEQ LR5 LR14 write_row ;;
    B output_lane ;;
write_row:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ; INC LR6 1 ; SET LR5 CR0 ;;
    DEC LR5 1 ;;
    BNE LR9 CR0 output_lane ;;
    HALT ;;
{% elif m == 257 and k == 384 %}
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
{% for p in range(3) %}
    {{ mac('LR1' if p % 2 else 'LR0', scalar, first and p == 0) }} ; {{ load_weight('LR1' if p == 0 else 'LR0') }}{% if not first and p == 0 %} ; INC LR3 1 ; DEC LR7 1{% elif not first and p == 2 %} ; BNE LR3 LR11 lane{% endif %} ;;
{% endfor %}
{% endmacro %}
{% macro store(ds) %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 LR14 ; SET LR5 CR0 ;;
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
    LD.MULT R0 LR2 {{ cr.in0 }} ; ADD LR11 LR3 LR7 ;;
    BLT.S LR11 {{ cr.last_lane }} lane ;;
    SET LR11 {{ cr.last_lane }} ;;
lane:
    {{ dot('LR3') }}
    BEQ LR3 {{ cr.last_lane }} next_input ;;
    B store_tile ;;
next_input:
    INC LR2 1 ; SET LR3 CR0 ;;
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
{% set fast = false %}
{% macro load_weight() %}
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1
{%- endmacro %}
{% macro store(ds, end_row=false) %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1{% if end_row and fast %} ; SET LR8 LR2 ; DEC LR10 1{% endif %} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR8 CR0 ;;
    DEC LR5 1 ; SET LR10 {{ cr.rows }} ; SET LR11 CR0 ;;
    SET LR12 CR0 ; SET LR13 CR0 ;;
row:
{% if in1_d1 % 128 == 0 and in1_d2 == n and n % 128 == 0 %}
    SET LR2 LR12 ; SET LR3 CR0 ; SET LR6 {{ cr.tiles }} ;;
    SET LR4 LR14 ;; DEC LR4 3 ;;
    DEC LR3 1 ; DEC LR2 {{ in1_d1 // 128 }} ;;
    LD.MULT R0 LR2 {{ cr.in1 }} ; INC LR2 {{ in1_d1 // 128 }} ;;
copy_column:
    MULT.EE LR13 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; AGG.SUM.FIRST LR3 {{ cr.one }}.L ; LD.MULT R0 LR2 {{ cr.in1 }} ; INC LR3 1 ; INC LR2 {{ in1_d1 // 128 }} ; BNE LR3 LR4 copy_column ;;
    MULT.EE LR13 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; AGG.SUM.FIRST LR3 {{ cr.one }}.L ; INC LR3 1 ;;
    ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; DEC LR6 1 ;;
    BEQ LR6 CR0 copy_done ;;
    SET LR3 CR0 ; LD.MULT R0 LR2 {{ cr.in1 }} ; INC LR2 {{ in1_d1 // 128 }} ;; DEC LR3 1 ; B copy_column ;;
copy_done:
    INC LR13 1 ;;
    BNE LR13 LR14 copy_advance_done ;;
    SET LR13 CR0 ; INC LR12 1 ;;
copy_advance_done:
{% if in1_d0 == 2 %}
    SET LR4 CR0 ;; INC LR4 {{ in1_d1 // 128 }} ;;
    BNE LR12 LR4 copy_batch_done ;;
{% for i in range(((in1_d2 - 1) * (in1_d1 // 128)) // 255) %}    INC LR12 255 ;;
{% endfor %}    INC LR12 {{ ((in1_d2 - 1) * (in1_d1 // 128)) % 255 }} ;;
copy_batch_done:
{% endif %}
{% endif %}
    SET LR4 CR0 ; SET LR6 {{ cr.tiles }} ;;
    DEC LR4 1 ;;
    {{ load_weight() }} ;;
tile:
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; {{ load_weight() }} ; SET LR2 LR8 ; {% if fast %}SET LR7 {{ cr.k }}{% else %}SET LR3 LR11{% endif %} ;;
{% if not fast %}
    SET LR7 {{ cr.k }} ;;
{% endif %}
chunk:
{% if fast %}
    LD.MULT R0 LR2 {{ cr.in0 }} ; SET LR3 CR0 ;;
    DEC LR3 1 ;;
{% else %}
    LD.MULT R0 LR2 {{ cr.in0 }} ; DEC LR3 1 ;;
{% endif %}
{% if fast %}
{% macro fastmac(i) %}
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; {{ load_weight() }} ; INC LR3 1 {% if i == 125 %}; SUB LR7 LR7 LR14{% elif i == 126 %}; INC LR2 1{% elif i == 127 %}; BNE LR7 CR0 chunk{% endif %} ;;
{% endmacro %}
{% for i in range(32) %}{{ fastmac(i * 4) }}{{ fastmac(i * 4 + 1) }}{{ fastmac(i * 4 + 2) }}{{ fastmac(i * 4 + 3) }}{% endfor %}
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
    INC LR2 1 ; SET LR3 CR0 {% if k % in0_d3 == 0 %}; SUB LR7 LR7 LR15{% endif %} ;;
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
    HALT ;;
{% endif %}
