{% macro pair(last) %}
    MULT.RC.VE LR0 LR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR1 1 ; INC LR8 1 ; LD.MULT.CYCLIC LR8 {{ cr.w }} LR0 ;;
    MULT.RC.VE LR0 LR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{% if not last %} ; INC LR8 1 ; LD.MULT.CYCLIC LR8 {{ cr.w }} LR0{% endif %} ;;
{% endmacro %}
{% macro activation() %}
{% if act_out0 == 'hardswish' %}
    LD.MULT R0 LR0 {{ cr.neg }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_out0 }}.L ; ACC.MAX ;;
{% else %}
    LD.MULT R0 LR0 {{ cr.neg }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_out0 }}.L ; ACC.ADD ;;
    ACTIVATE.QUANTIZE relu6 {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.tmp }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.tmp }} ;;
    LD.MULT.CYCLIC LR0 {{ cr.neg }} LR0 ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_out0 }}.L ; ACC.ADD.FIRST ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_out0 }}.L ; ACC.SUB ;;
{% endif %}
{% endmacro %}
{% if k == 8 and m == 1 and n <= 128 %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR8 CR0 ;;
    DEC LR5 1 ; DEC LR8 1 ; SET LR1 CR0 ;;
{% for i in range(5) %}
    INC LR5 1 ; LD.LUT {{ i }} {{ cr.lut }} LR5 ;;
{% endfor %}
    SET LR5 CR0 ; DEC LR1 1 ; LD.MULT R0 LR0 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR5 {{ cr.b }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR5 1 ; LD.MULT.CYCLIC LR5 {{ cr.b }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR8 1 ; LD.MULT.CYCLIC LR8 {{ cr.w }} LR0 ;;
{% for t in range(8) %}
    {{ pair(loop.last) }}
{% endfor %}
    {{ activation() }}
    ACTIVATE.QUANTIZE generic {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR0 ;;
    HALT ;;
{% else %}
{% macro taps(count) %}
{% for i in range(count) %}
    MULT.RC.VE LR0 LR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR1 1{% if not loop.last or count != ((k - 1) % 128 + 1) %} ; INC LR8 1 ; LD.MULT.CYCLIC LR8 {{ cr.w }} LR0{% endif %} ;;
{% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR10 CR0 ; SET LR11 CR0 ;;
    DEC LR11 1 ; SET LR5 CR0 ; SET LR12 {{ cr.m }} ;;
    DEC LR5 1 ;;
{% for i in range(5) %}
    INC LR5 1 ; LD.LUT {{ i }} {{ cr.lut }} LR5 ;;
{% endfor %}
pixel:
    SET LR5 CR0 ; SET LR8 CR0 ; SET LR7 {{ cr.tiles }} ;;
    DEC LR5 1 ; DEC LR8 1 ;;
tile:
    INC LR5 1 ; LD.MULT.CYCLIC LR5 {{ cr.b }} LR0 ; SUB LR6 LR10 CR1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR5 1 ; LD.MULT.CYCLIC LR5 {{ cr.b }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR8 1 ; LD.MULT.CYCLIC LR8 {{ cr.w }} LR0 ;;
{% if k > 128 %}
    SET LR13 CR0 ;;
    INC LR13 {{ (k - 1) // 128 }} ;;
block:
    LD.MULT R0 LR6 {{ cr.in0 }} ; INC LR6 1 ; SET LR1 CR0 ;;
    DEC LR1 1 ; SET LR14 CR0 ;;
    INC LR14 4 ;;
part:
{% for t in range(32) %}
    MULT.RC.VE LR0 LR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR1 1 ; INC LR8 1 ; LD.MULT.CYCLIC LR8 {{ cr.w }} LR0 ;;
    MULT.RC.VE LR0 LR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR8 1 ; LD.MULT.CYCLIC LR8 {{ cr.w }} LR0{% if loop.last %} ; DEC LR14 1 ; BNE LR14 CR1 part{% endif %} ;;
{% endfor %}
    DEC LR13 1 ; BNE LR13 CR1 block ;;
{% endif %}
    LD.MULT R0 LR6 {{ cr.in0 }} ; INC LR6 1 ; SET LR1 CR0 ;;
    DEC LR1 1 ;;
{% set count = (k - 1) % 128 + 1 %}
{% for part in range((count + 31) // 32) %}
{% for t in range([32, count - part * 32]|min) %}
    {{ pair(part == (count - 1) // 32 and loop.last) }}
{% endfor %}
{% endfor %}
    {{ activation() }}
    BEQ LR7 CR1 last ;;
    ACTIVATE.QUANTIZE generic {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR11 ; INC LR11 1 ; DEC LR7 1 ; B tile ;;
last:
    ACTIVATE.QUANTIZE generic {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR11 ; INC LR11 1 ; INC LR10 {{ (k + 127) // 128 }} ; DEC LR12 1 ; BNE LR12 CR1 pixel ;;
    HALT ;;
{% endif %}
