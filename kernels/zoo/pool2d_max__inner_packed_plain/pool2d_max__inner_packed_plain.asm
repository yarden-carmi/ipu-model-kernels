{% set ip = (128 // in0_d3) if in0_d3 <= 128 and in0_d2 % (128 // in0_d3) == 0 else 1 %}
{% set op = (128 // out0_d3) if out0_d3 <= 128 and out0_d2 % (128 // out0_d3) == 0 else 1 %}
{% set hybrid = ip == 1 and in0_d3 <= 128 %}
{% macro pair(i, first, branch='') %}
    {# RC can start within three lanes of a 16-lane boundary. #}
    {% set vector = i % 8 in [0, 1, 7] %}
    {% set step = 2 if (i - 1) % 8 in [0, 1, 7] else 1 %}
    {% if vector %}
    MULT.RC.VE LR4 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.MAX{{ '.FIRST' if first else '' }} LR3 {{ cr.pair }}.L ; INC LR4 {{ step }} ; INC LR3 1 {{ branch }} ;;
    {% else %}
    MULT.EE LR4 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.MAX{{ '.FIRST' if first else '' }} LR3 {{ cr.one }}.L ; INC LR4 {{ step }} ; INC LR3 1 ;;
    MULT.EE LR4 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.MAX LR3 {{ cr.one }}.L ; INC LR4 1 {{ branch }} ;;
    {% endif %}
{% endmacro %}
{% macro scan(first, tag, offset, dest) %}
    SET LR3 CR0 ; SET LR4 CR0 ;;
    {% if dest %}INC LR3 {{ dest }} ;;{% endif %}
    DEC LR3 1 ;;
    {% if offset %}INC LR4 {{ offset }} ;;{% endif %}
    {% if hybrid %}
    DEC LR4 2 ; SET LR6 CR0 ;;
scan_{{ tag }}:
    {% for i in range(8) %}
    {{ pair(i, first, '; INC LR6 1 ; BLT.S LR6 LR7 scan_' ~ tag if loop.last else '') }}
    {% endfor %}
    {% for i in range(out0_d3 % 8) %}
    {{ pair(i, first) }}
    {% endfor %}
    {% else %}
    DEC LR4 1 ;;
scan_{{ tag }}:
    MULT.EE LR4 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.MAX{{ '.FIRST' if first else '' }} LR3 {{ cr.one }}.L ; INC LR4 1 ; INC LR3 1 ;;
    MULT.EE LR4 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.MAX LR3 {{ cr.one }}.L ; INC LR4 1 ; BLT.S LR3 LR5 scan_{{ tag }} ;;
    {% endif %}
{% endmacro %}
{% macro load_row() %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    {% if hybrid %}LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;{% endif %}
    INC LR1 1 ;;
    {% if ip == 1 and in0_d3 > 128 %}LD.MULT R1 LR1 {{ cr.in0 }} ;; INC LR1 1 ;;{% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    {% if hybrid %}
    SET LR7 CR0 ;;
    INC LR7 {{ out0_d3 // 8 - 1 }} ;;
    {% endif %}
row:
{% for j in range(op) %}
    {% if not hybrid %}
    SET LR5 CR0 ;;
    INC LR5 {{ (j + 1) * out0_d3 - 1 }} ;;
    {% endif %}
    {{ load_row() }}
    {{ scan(true, 'top' ~ j, 0, j * out0_d3) }}
    {% if ip == 1 %}
    {{ load_row() }}
    {% endif %}
    {{ scan(false, 'bottom' ~ j, in0_d3 if ip > 1 else 0, j * out0_d3) }}
{% endfor %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.outds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    INC LR2 1 ;;
    BLT.S LR2 {{ cr.rows }} row ;;
    HALT ;;
