.PHONY: all check-versions clean install test update

DOTFILES := .bashrc .bash_aliases .vimrc

all: install

check-versions:
	./bin/check-versions.sh

clean:
	./bin/clean.sh

install:
	for file in $(DOTFILES); do \
		cmp -s "$$file" "$$HOME/$$file" || \
		install -m 600 --backup=numbered "$$file" "$$HOME/$$file" || exit 1; \
	done
	mkdir -p "$$HOME/.vim/.undo"

test:
	shellcheck bin/* .bashrc .bash_aliases

update:
	./bin/update.sh
