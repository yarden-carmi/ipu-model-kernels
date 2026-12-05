{% macro scan(first, tag) %}
    LD.MULT R0 LR1 {{ cr.in0 }} ; SET LR3 CR0 ; SET LR4 CR0 ;;
    DEC LR4 1 ;;
    DEC LR3 1 ;;
    INC LR1 1 ;;
    BEQ {{ cr.chunks }} CR1 single_{{ tag }} ;;
    LD.MULT R1 LR1 {{ cr.in0 }} ;;
single_{{ tag }}:
    DEC LR1 1 ;;
    ADD LR1 LR1 {{ cr.chunks }} ;;
{% if out0_d3 <= 32 %}
    {% for col in range(out0_d3) %}
    MULT.EE LR4 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.MAX{{ '.FIRST' if first else '' }} LR3 {{ cr.one }}.L ; INC LR4 1 ; INC LR3 1 ;;
    MULT.EE LR4 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.MAX LR3 {{ cr.one }}.L ; INC LR4 1 ;;
    {% endfor %}
{% else %}
scan_{{ tag }}:
    MULT.EE LR4 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.MAX{{ '.FIRST' if first else '' }} LR3 {{ cr.one }}.L ; INC LR4 1 ; INC LR3 1 ;;
    MULT.EE LR4 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.MAX LR3 {{ cr.one }}.L ; INC LR4 1 ; BLT.S LR3 {{ cr.lastcol }} scan_{{ tag }} ;;
{% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
row:
    {{ scan(true, 'top') }}
    {{ scan(false, 'bottom') }}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.outds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    INC LR2 1 ;;
    BLT.S LR2 {{ cr.rows }} row ;;
    HALT ;;
