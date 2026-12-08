{% macro scan(ptr, first, label) %}
{% if out0_d3 == 56 %}
    LD.MULT R0 LR{{ ptr }} {{ cr.in0 }} ; SET LR8 CR0 ; SET LR9 CR0 ; SET LR11 CR0 ;;
    LD.MULT.CYCLIC LR{{ ptr }} {{ cr.in0 }} LR15 ; INC LR11 1 ; SET LR10 CR0 ;;
    MULT.EE LR8 CR1 0 LR15 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.MAX{{ '.FIRST' if first else '' }} LR9 {{ cr.one }}.L ;;
    MULT.EE LR11 CR1 0 LR15 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.MAX LR9 {{ cr.one }}.L ; DEC LR8 1 ; SET LR12 CR0 ;;
    INC LR11 2 ;;
    {% if not first %}scan_{{ label }}:{% endif %}
    {% for repeat in range(3 if first else 1) %}
    {% for trip in range(2) %}
    {% for x in range(8) %}
    {% if x in [0, 1, 6, 7] %}
    MULT.RC.VE LR8 CR1 0 LR15 {{ cr.three }}.L {{ cr.qf_in0 }}.L ; AGG.MAX{{ '.FIRST' if first else '' }} LR9 {{ cr.three }}.L ; INC LR9 1 {% if x != 6 %}; INC LR8 2{% endif %} ; INC LR10 2 ;;
    {% else %}
    MULT.EE LR8 CR1 0 LR15 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.MAX{{ '.FIRST' if first else '' }} LR9 {{ cr.one }}.L ; INC LR9 1 {% if x == 2 %}; INC LR8 2{% endif %} ;;
    MULT.EE LR10 CR1 0 LR15 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.MAX LR9 {{ cr.one }}.L ; INC LR10 2 ;;
    MULT.EE LR8 CR1 0 LR15 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.MAX LR9 {{ cr.one }}.L ; INC LR8 2 ;;
    {% endif %}
    {% endfor %}
    {% endfor %}
    {% endfor %}
    {% if not first %}INC LR12 1 ; BLT.S LR12 {{ cr.six }} scan_{{ label }} ;;{% endif %}
    {% for x in range(7) %}
    {% if x in [0, 1, 6] %}
    MULT.RC.VE LR8 CR1 0 LR15 {{ cr.three }}.L {{ cr.qf_in0 }}.L ; AGG.MAX{{ '.FIRST' if first else '' }} LR9 {{ cr.three }}.L ; INC LR9 1 {% if x != 6 %}; INC LR8 2{% endif %} ; INC LR10 2 ;;
    {% else %}
    MULT.EE LR8 CR1 0 LR15 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.MAX{{ '.FIRST' if first else '' }} LR9 {{ cr.one }}.L ; INC LR9 1 {% if x == 2 %}; INC LR8 2{% endif %} ;;
    MULT.EE LR10 CR1 0 LR15 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.MAX LR9 {{ cr.one }}.L ; INC LR10 2 ;;
    MULT.EE LR8 CR1 0 LR15 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.MAX LR9 {{ cr.one }}.L ; INC LR8 2 ;;
    {% endif %}
    {% endfor %}
{% else %}
    LD.MULT R0 LR{{ ptr }} {{ cr.in0 }} ; SET LR8 CR0 ; SET LR9 CR0 ; SET LR11 CR0 ;;
    MULT.EE LR8 CR1 0 LR15 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.MAX{{ '.FIRST' if first else '' }} LR9 {{ cr.one }}.L ; INC LR11 1 ; SET LR10 CR0 ;;
    MULT.EE LR11 CR1 0 LR15 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.MAX LR9 {{ cr.one }}.L ; INC LR8 2 ; INC LR10 1 ;;
{% if out0_d3 > 1 %}
scan_{{ label }}:
{% for i in range(5 if (out0_d3 - 1) % 5 == 0 else 1) %}
    MULT.EE LR10 CR1 0 LR15 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.MAX{{ '.FIRST' if first else '' }} LR9 {{ cr.one }}.L ; INC LR9 1 ; INC LR11 2 ;;
    MULT.EE LR8 CR1 0 LR15 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.MAX LR9 {{ cr.one }}.L ; INC LR10 2 ;;
    MULT.EE LR11 CR1 0 LR15 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.MAX LR9 {{ cr.one }}.L ; INC LR8 2 {% if loop.last %}; BLT.S LR9 {{ cr.endcol }} scan_{{ label }}{% endif %} ;;
{% endfor %}
{% endif %}
{% endif %}
{% endmacro %}
{% macro output_row(rows, label) %}
    {{ scan(4, true, label ~ '_0') }}
    {{ scan(5, false, label ~ '_1') }}
{% if rows == 3 %}
    {{ scan(6, false, label ~ '_2') }}
{% endif %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.valid }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR15 CR0 ;;
channel:
    SET LR4 LR0 ;;
    SET LR5 LR4 ;; INC LR5 1 ;;
    {{ output_row(2, 'top') }}
{% if out0_d2 > 1 %}
    SET LR3 CR0 ;;
    INC LR3 1 ;;
row:
    SET LR4 LR0 ;; INC LR4 1 ;;
    SET LR5 LR4 ;; INC LR5 1 ;;
    SET LR6 LR5 ;; INC LR6 1 ;;
    {{ output_row(3, 'body') }}
    INC LR0 1 ; INC LR3 1 ;;
    INC LR0 1 ; BLT.S LR3 {{ cr.oh }} row ;;
{% endif %}
    INC LR2 1 ;;
    INC LR0 2 ; BLT.S LR2 {{ cr.channels_count }} channel ;;
    HALT ;;
