{# Four query rows share each loaded key row. Reduce directly into the packed output. #}
{% macro columns(next) %}
    MULT.RC.VV LR0 R0 0 LR14 {{ cr.widths }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR12 {{ cr.widths }}.L ; SUB LR12 LR12 {{ cr.width }}.H ;;
    {% for slot in range(1, 4) %}
    MULT.RC.VV LR{{ slot }} R0 0 LR14 {{ cr.widths }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR12 {{ cr.widths }}.L ; ADD LR12 LR12 {{ cr.width }}.L ;
    {% if loop.last %}
      {% if next %} LD.MULT R0 LR8 {{ cr.in1 }} ; INC LR8 1
      {% else %} LD.MULT.CYCLIC LR9 {{ cr.bias }} LR14 ; INC LR9 1 {% endif %}
    {% endif %} ;;
    {% endfor %}
{% endmacro %}
    SET LR5 CR0 ; SET LR8 CR0 ; SET LR10 CR0 ;;
    SET LR14 CR0 ; DEC LR8 1 ; DEC LR5 1 ;;
    DEC LR10 1 ; SET LR2 {{ cr.slots }}.L ;;
    {% if s0_k == 64 %}
    INC LR1 64 ; SET LR3 {{ cr.slots }}.L ;;
    INC LR3 64 ;;
    {% else %}
    SET LR1 {{ cr.slots }}.L ; SET LR2 {{ cr.slots }}.H ; SET LR3 {{ cr.slots }}.H ;;
    INC LR3 128 ;;
    {% endif %}
head:
    SET LR11 {{ cr.groups }} ; SET LR9 CR0 ;;
    DEC LR9 1 ; B tile ;;
rewind:
    SUB LR8 LR8 {{ cr.width }}.L ;;
tile:
    LD.MULT.CYCLIC LR5 {{ cr.in0 }} LR14 ; INC LR5 1 ; SET LR12 {{ cr.width }}.H ;;
    {% if s0_k == 128 %}
    LD.MULT.CYCLIC LR5 {{ cr.in0 }} LR1 ; INC LR5 1 ;;
    {% endif %}
    LD.MULT.CYCLIC LR5 {{ cr.in0 }} LR2 ; INC LR5 1 ;;
    {% if s0_k == 128 %}
    LD.MULT.CYCLIC LR5 {{ cr.in0 }} LR3 ; INC LR5 1 ;;
    {% endif %}
    LD.MULT R0 LR8 {{ cr.in1 }} ; INC LR8 1 ;;
    {% for col in range(s0_n) %}
    {{ columns(not loop.last) }}
    {% endfor %}
    MULT.RC.VE LR14 CR1 0 LR14 {{ cr.widths }}.H {{ cr.qf_bias }}.L ; ACC.ADD ;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.widths }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ; INC LR10 1 ; DEC LR11 1 ; BLT.S CR1 LR11 rewind ;;
    BEQ LR15 CR1 done ;;
    DEC LR15 1 ; B head ;;
done:
    HALT ;;
